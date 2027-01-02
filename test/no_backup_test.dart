import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// v2.0.18: an Android phone with backup on put RepLiT's sign-in, a saved
/// report and the person's name into their Google account, and onto the next
/// phone.
void main() {
  const main = 'android/app/src/main';

  test('nothing of the app is copied off the phone', () {
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/no_backup"'));

    final rules = File('$main/res/xml/no_backup.xml').readAsStringSync();
    for (final way in ['cloud-backup', 'device-transfer']) {
      final part = rules.split('<$way>')[1].split('</$way>')[0];
      for (final domain in [
        'root',
        'file',
        'database',
        'sharedpref',
        'external',
      ]) {
        expect(
          part,
          contains('<exclude domain="$domain" path="." />'),
          reason: way,
        );
      }
      expect(part, isNot(contains('<include')), reason: way);
    }
  });
}
