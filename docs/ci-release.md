# Building and releasing the app without a laptop

Every push to `main` builds Google Play's copy of the app on GitHub's servers, and
**Google Play upload** (`play-upload.yml`) sends it to open testing. Nobody's laptop is
involved. What Google Play needs is in `docs/play-release.md`.

Until v2.0.17 the same workflow also made an APK, for the download page and for Firebase
App Distribution. Both ended on 2 January 2027 (v2.0.18): RepLiT comes from Google Play
only.

The iPhone app has its own workflow and installs differently: `docs/ios-sideload.md`.

The workflow is `.github/workflows/android-release.yml`. This page is the one-time
setup it needs. Until every item below exists, runs stop at the first step and name
what is missing.

---

## What the workflow does

1. Checks every secret and variable below is set
2. Runs `flutter analyze` and `flutter test`. A failing test stops the release
3. Writes `google-services.json` and `env.json` from secrets
4. Builds Google Play's app bundle, signed with the upload key, with a build number that
   rises every run
5. **Stops** if the bundle asks to install apps, or the Render address is not compiled in
6. Keeps the bundle on the run's page as `RepLiT-play-<run number>`, for **Google Play
   upload**
7. Makes the version's **GitHub release** (`android-v<version>`): what is new, and a
   `latest.json`. There is no app file in it. `latest.json` names the newest version to
   iPhones, to the backend, and to **Check for updates** in the old file (up to v2.0.17),
   which then shows how to move to Google Play
8. Asks the backend to check for it at once (`POST /app-updates/check`, backend
   v1.12.32), so phones that still run the old file are told within seconds that it is
   outdated, not at the backend's own check every 2 minutes. It sends the backend nothing
   (the backend reads the release from GitHub) and never fails the release
9. Deletes the secret files from the build machine

**A build to try out first** (since v2.0.12): run the workflow by hand on a branch
other than `main` (Actions → Android release → Run workflow → pick the branch). It
builds an APK signed with the team's debug key and keeps it on that run's page for a
week, as `RepLiT-trial-<run number>`. Nobody is sent it, no release is made, and Google
Play gets nothing. It is not Google Play's copy, so it says on its home screen that it is
outdated.

---

## One-time setup

Do these in order. Each takes a few minutes.

### 1. Add the secrets — GitHub

`github.com/M2STZ-Crew/replit-android` → **Settings → Secrets and variables → Actions**.

Each command below, run in **PowerShell on the laptop that has the files**, copies a
value straight to the clipboard, so it never appears on screen or in a chat. Paste it
into **New repository secret**.

| Secret name | Copy it with |
|---|---|
| `GOOGLE_SERVICES_JSON` | `Get-Content -Raw android\app\google-services.json \| Set-Clipboard` |
| `MAPBOX_TOKEN` | `(Get-Content -Raw env.json \| ConvertFrom-Json).MAPBOX_TOKEN \| Set-Clipboard` |
| `DEBUG_KEYSTORE_BASE64` (trial builds only) | `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\.android\debug.keystore")) \| Set-Clipboard` |

Run the first two from the project folder. Use the **mobile-only** Mapbox token here,
not the URL-restricted one the websites use. The upload key's four secrets are in
`docs/play-release.md`, section 1.

### 2. Add the variable — GitHub

Same page, **Variables** tab → **New repository variable**. It is not secret.

| Variable name | Value |
|---|---|
| `REPLIT_API_BASE` | `https://replit-backend-2li4.onrender.com` |

Nothing reads the secret `FIREBASE_SERVICE_ACCOUNT_JSON` or the variables
`FIREBASE_TESTER_GROUPS` and `PLAY_SWITCH` any more: they can be deleted.

### 3. Run it

**Actions → Android release → Run workflow**. It takes about ten minutes. When it goes
green, Google Play gets the bundle.

---

## For teammates: installing

Get [RepLiT on Google Play](https://play.google.com/store/apps/details?id=com.m2stz.replit),
which updates it too. A phone that still has the old file needs it uninstalled first
(`docs/play-release.md`, at the end).

---

## Things that will bite

**The upload key must not be lost.** Google Play accepts bundles signed with it alone.
GitHub secrets cannot be read back, so the secret is not a backup: keep the file and its
passwords in a password manager.

**A trial build and Google Play's copy do not go over each other.** They are signed with
different keys, so Android asks for the other one to be uninstalled first. Trial builds go
over each other: all are signed with one debug key, and the workflow checks that.

**Changing a URL needs a new build.** The backend address is compiled in. Update the
variable, then **Run workflow**.
