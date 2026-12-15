import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Google Play uploads by CI (15 Dec 2026): "create a ci/cd in automating not
/// to manually uploading the aab file in play console in every new updates."
///
/// The repository is public, so these pin what keeps the Play sign-in to
/// releases from main: no pull-request trigger, GitHub's short-lived token
/// only in the jobs that need it, the sign-in action pinned to a commit, and
/// no key anywhere (Workload Identity Federation, docs/play-release.md).
void main() {
  final upload = File('.github/workflows/play-upload.yml').readAsStringSync();
  final promote = File('.github/workflows/play-promote.yml').readAsStringSync();
  final script = File('.github/scripts/play_publish.py').readAsStringSync();
  const auth =
      'google-github-actions/auth@7c6bc770dae815cd3e89ee6cdf493a5fab2cc093';

  test('only a finished release from main, or the button, uploads', () {
    expect(upload, contains('workflows: ["Android release"]'));
    expect(upload, contains('branches: [main]'));
    expect(
      upload,
      contains("github.event.workflow_run.conclusion == 'success'"),
    );
    expect(upload, contains(r'if [ "$BRANCH" != "main" ]'));
    for (final w in [upload, promote]) {
      expect(w, isNot(contains('pull_request')));
      expect(w, isNot(contains('secrets.')), reason: 'no key, no secret');
      expect(w, contains('vars.PLAY_WIF_PROVIDER'));
      expect(w, contains('vars.PLAY_SERVICE_ACCOUNT'));
      expect(w, contains('$auth # v3.0.0'));
      expect(w, contains('create_credentials_file: false'));
      expect(w, contains('persist-credentials: false'));
      // Read-only at the top; the job alone may ask for GitHub's token.
      expect(w, contains('permissions:\n  contents: read\n'));
    }
    expect(promote, contains("if: github.ref == 'refs/heads/main'"));
    expect(promote, isNot(contains('workflow_run')));
  });

  test('each release goes to open testing; production is a button', () {
    expect(upload, contains('--track beta'));
    expect(upload, contains('RepLiT-play-'));
    expect(upload, contains('release_notes.py'));
    expect(promote, contains('--source beta --target production'));
    expect(promote, contains('workflow_dispatch:'));
  });

  test('not set up yet: a notice, not a failed run', () {
    expect(upload, contains('Google Play upload is not set up yet'));
    expect(upload, contains("if: steps.setup.outputs.ready == 'true'"));
  });

  test('the script keeps Play\'s notes general and short', () {
    expect(script, contains('NOTES_LIMIT = 500'));
    expect(script, contains('FALLBACK_NOTES = "Bug fixes and improvements."'));
    expect(script, contains('"status": "completed"'));
    expect(script, contains('PLAY_ACCESS_TOKEN'));
    expect(script, isNot(contains('import requests')), reason: 'stdlib only');
  });
}
