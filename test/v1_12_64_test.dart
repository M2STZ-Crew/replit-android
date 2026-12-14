import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// v1.12.64: Google Play's copy left out location "All the time" (answered
/// "Leave it out for now", 26 Nov 2026), and v1.12.65 left the responders'
/// foreground service out of it too. Since v1.12.67 both copies have both
/// again (test/v1_12_67_test.dart); what stays from v1.12.64 is here.
void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();

  test('the responders\' foreground service is declared', () {
    expect(
      manifest,
      contains('"android.permission.FOREGROUND_SERVICE_LOCATION"'),
    );
  });
}
