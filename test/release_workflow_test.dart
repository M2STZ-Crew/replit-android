import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// App v1.12.41, with backend v1.12.32 (13 November 2026: "the "new update"
/// push notification doesn't work on my android phone"). The backend told
/// phones of a release at its next check, 10 minutes apart, and by then the
/// phone had updated from the banner. The release workflow now asks the
/// backend to check as soon as the release is published
/// (POST /app-updates/check), so "New Update!" goes within seconds.
///
/// Since v2.0.18 (2 January 2027: "end it. and remove that download page also,
/// because we are in google play now!") main builds Google Play's copy alone,
/// and the backend tells only the phones that still run the old file.
void main() {
  final workflow = File(
    '.github/workflows/android-release.yml',
  ).readAsStringSync();
  const ask = 'Tell phones that still run the old file';
  const name = 'Name the newest version on GitHub Releases';

  /// One step of the job: from its `- name:` to the next step's.
  String step(String name) {
    final start = workflow.indexOf('- name: $name');
    expect(start, isNonNegative, reason: 'no step "$name"');
    final next = workflow.indexOf('\n      - name: ', start + 1);
    return workflow.substring(start, next < 0 ? workflow.length : next);
  }

  test('main makes no app file, and a trial goes to nobody', () {
    const elsewhere = "if: github.ref != 'refs/heads/main'";
    for (final trial in [
      "Check the trial's signing key before building",
      'Build the trial APK',
      "Check the trial's signature and its backend",
      'Keep the trial build',
    ]) {
      expect(step(trial), contains(elsewhere), reason: trial);
    }
    expect('flutter build apk'.allMatches(workflow), hasLength(1));
    // Firebase App Distribution sent the same file to the team.
    expect(workflow, isNot(contains('firebase-tools')));
    expect(workflow, isNot(contains('appdistribution')));
    final body = step(name);
    expect(body, contains("if: github.ref == 'refs/heads/main'"));
    expect(
      body,
      contains(r'gh release create "$tag" "$RUNNER_TEMP/latest.json" \'),
    );
    expect(
      body,
      contains(r'gh release upload "$tag" "$RUNNER_TEMP/latest.json" \'),
    );
  });

  test('old copies can still read which version is out', () {
    // Up to v2.0.17 they read latest.json only with all of these, the APK a
    // plain file name, its size over 0 and its checksum 64 hex digits; and with
    // switch_to_play they show how to move to Google Play.
    final body = step(name);
    expect(
      body,
      contains(
        r"'{version: $version, build: $build, tag: $tag, "
        'apk: "RepLiT-is-on-Google-Play.apk", size: 1, sha256: ("0" * 64), '
        r"notes: $notes, switch_to_play: true}'",
      ),
    );
    expect(body, contains('This RepLiT is outdated'));
    expect(body, contains('Luma na ang RepLiT na ito'));
  });

  test('the release asks for "New Update!" once it is published', () {
    final publish = workflow.indexOf('- name: $name');
    expect(publish, isNonNegative);
    expect(workflow.indexOf('- name: $ask'), greaterThan(publish));

    final body = step(ask);
    expect(body, contains(r'url="${REPLIT_API_BASE%/}/app-updates/check"'));
    expect(body, contains(r'-X POST "$url"'));
    // Asked again until the backend names the version just published:
    // GitHub can name the new release a moment late.
    expect(body, contains(r'if [ "$found" = "$version" ]'));
    expect(body, contains('sleep 15'));
  });

  test('the ask never fails the release, and sends nothing', () {
    final body = step(ask);
    // The backend's own check, every 2 minutes, is there if it cannot be
    // reached.
    expect(body, contains('continue-on-error: true'));
    // The backend reads the release from GitHub; the ask carries no data
    // and no secret.
    expect(body, isNot(contains('secrets.')));
    expect(body, isNot(contains(' -d ')));
    expect(body, isNot(contains('--data')));
  });
}
