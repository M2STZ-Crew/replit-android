"""Send a RepLiT app bundle to Google Play, or move a release to production.

15 Dec 2026: "create a ci/cd in automating not to manually uploading the aab
file in play console in every new updates."

    python3 play_publish.py upload --aab app-release.aab --track beta \
        --name 1.12.69 --notes release-notes.txt
    python3 play_publish.py promote --source beta --target production \
        [--version-code 71]

`upload` puts the bundle on a track (beta is Play's open testing) as a full
rollout, with the release's "What's new" in general words, and sends the
change for Google's review. `promote` copies the newest full release of one
track to another, notes and all, and sends that for review.

The access token comes from PLAY_ACCESS_TOKEN: google-github-actions/auth
signs in as the release service account through Workload Identity Federation,
so there is no key file to leak (docs/play-release.md). Standard library only,
so the runner installs nothing.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

PACKAGE = os.environ.get("PLAY_PACKAGE", "com.m2stz.replit")
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"

# Google Play allows 500 characters of "What's new" per language.
NOTES_LIMIT = 500
FALLBACK_NOTES = "Bug fixes and improvements."


class PlayError(Exception):
    def __init__(self, status: int, detail: str):
        super().__init__(f"Google Play answered {status}: {detail}")
        self.status = status
        self.detail = detail


def call(method: str, url: str, token: str, *, body=None, data: bytes | None = None,
         content_type: str = "application/json", timeout: int = 120) -> dict:
    headers = {"Authorization": f"Bearer {token}"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
    if data is not None:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            raw = response.read()
    except urllib.error.HTTPError as e:
        raise PlayError(e.code, e.read().decode("utf-8", errors="replace")) from None
    return json.loads(raw) if raw else {}


def play_notes(text: str) -> str:
    """release_notes.py's list, as Play shows it: one line per item, no
    heading, cut at whole items to fit Play's 500 characters."""
    items = []
    for line in text.replace("\r\n", "\n").split("\n"):
        line = line.strip()
        if not line or line.lower().rstrip(":") in ("what's new", "whats new"):
            continue
        items.append("• " + line.lstrip("-*• ").strip())
    if not items:
        return FALLBACK_NOTES
    kept: list[str] = []
    for item in items:
        if len("\n".join(kept + [item])) > NOTES_LIMIT:
            break
        kept.append(item)
    return "\n".join(kept) if kept else items[0][:NOTES_LIMIT]


class Edit:
    """One Play Console edit: every change in it goes live together, or not
    at all."""

    def __init__(self, token: str):
        self.token = token
        self.id = call("POST", f"{API}/edits", token, body={})["id"]
        self.done = False

    def __enter__(self) -> "Edit":
        return self

    def __exit__(self, *exc) -> None:
        if not self.done:
            try:
                call("DELETE", f"{API}/edits/{self.id}", self.token)
            except PlayError:
                pass  # an abandoned edit expires by itself

    def commit(self) -> None:
        url = f"{API}/edits/{self.id}:commit"
        try:
            call("POST", url, self.token)
        except PlayError as e:
            # Some changes may not be sent for review through the API (for one,
            # while another change waits in Play Console). Commit them anyway
            # and say who has to press the button.
            if e.status != 400 or "changesNotSentForReview" not in e.detail:
                raise
            call("POST", url + "?changesNotSentForReview=true", self.token)
            print("::warning::Google Play saved the release but did not send it "
                  "for review: press \"Send changes for review\" in Play Console's "
                  "Publishing overview.")
        self.done = True


def upload(args: argparse.Namespace, token: str) -> None:
    aab = Path(args.aab)
    notes = play_notes(Path(args.notes).read_text(encoding="utf-8")) if args.notes else FALLBACK_NOTES
    with Edit(token) as edit:
        print(f"Uploading {aab.name} ({aab.stat().st_size / 1e6:.1f} MB)...")
        bundle = call(
            "POST", f"{UPLOAD}/edits/{edit.id}/bundles?uploadType=media", token,
            data=aab.read_bytes(), content_type="application/octet-stream", timeout=1800,
        )
        code = str(bundle["versionCode"])
        release = {
            "name": args.name,
            "versionCodes": [code],
            "status": "completed",
            "releaseNotes": [{"language": "en-US", "text": notes}],
        }
        call("PUT", f"{API}/edits/{edit.id}/tracks/{args.track}", token,
             body={"track": args.track, "releases": [release]})
        edit.commit()
    print(f"{args.name} (version code {code}) is on Google Play's {args.track} track.")
    print("What's new:\n" + notes)


def promote(args: argparse.Namespace, token: str) -> None:
    with Edit(token) as edit:
        source = call("GET", f"{API}/edits/{edit.id}/tracks/{args.source}", token)
        full = [r for r in source.get("releases", []) if r.get("status") == "completed"]
        if args.version_code:
            full = [r for r in full if str(args.version_code) in r.get("versionCodes", [])]
        if not full:
            raise SystemExit(f"::error::No full release on {args.source} to move"
                             + (f" with version code {args.version_code}." if args.version_code else "."))
        newest = max(full, key=lambda r: max(int(c) for c in r["versionCodes"]))
        release = {
            "name": newest.get("name", ""),
            "versionCodes": newest["versionCodes"],
            "status": "completed",
            "releaseNotes": newest.get("releaseNotes", []),
        }
        call("PUT", f"{API}/edits/{edit.id}/tracks/{args.target}", token,
             body={"track": args.target, "releases": [release]})
        edit.commit()
    print(f"{release['name']} (version code {', '.join(release['versionCodes'])}) "
          f"moved from {args.source} to {args.target}.")


def main(argv: list[str]) -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    sub = parser.add_subparsers(dest="command", required=True)
    up = sub.add_parser("upload")
    up.add_argument("--aab", required=True)
    up.add_argument("--track", default="beta")
    up.add_argument("--name", required=True)
    up.add_argument("--notes")
    pro = sub.add_parser("promote")
    pro.add_argument("--source", default="beta")
    pro.add_argument("--target", default="production")
    pro.add_argument("--version-code")
    args = parser.parse_args(argv)

    token = os.environ.get("PLAY_ACCESS_TOKEN", "")
    if not token:
        raise SystemExit("::error::No PLAY_ACCESS_TOKEN: sign in with google-github-actions/auth first.")
    try:
        (upload if args.command == "upload" else promote)(args, token)
    except PlayError as e:
        # Play's own words, e.g. a declaration still missing in Play Console.
        print(f"::error::{e}")
        sys.exit(1)


if __name__ == "__main__":
    main(sys.argv[1:])
