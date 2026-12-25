import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:replit/location/live_position.dart';

/// v1.12.69 (15 Dec 2026): a responder's location sharing runs as Android's
/// foreground service, with its notification, and keeps going in the
/// background.
///
/// Found filming Google Play's foreground-service video: after "I am going"
/// the app said "Sharing your location", but Android showed no notification
/// and the service never entered the foreground. geolocator hands a second
/// caller the position stream that is already open and ignores the new
/// settings; the map's stream was always open first, so the tracker's
/// foreground-service settings were dropped. The behaviour is tested in
/// responder_test.dart against a fake that caches the same way; this file
/// pins what keeps it from coming back.
///
/// v2.0.3 (25 Dec 2026): it did come back, through a package. The blue dot
/// drew from the map package's own source, which opens a stream by itself, so
/// a run begun after a look at the map was not a foreground service. The dot
/// draws from LivePosition now (v2_0_3_test.dart).
void main() {
  /// The files of lib/ that say [words].
  List<String> saying(Pattern words) => [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          f.readAsStringSync().contains(words))
        f.path.replaceAll(r'\', '/'),
  ];

  test('only LivePosition opens a position stream', () {
    expect(saying('getPositionStream('), ['lib/location/live_position.dart']);
  });

  test('no map draws its dot from the package\'s own position stream', () {
    expect(saying('fromGeolocatorPositionStream('), isEmpty);
    expect(saying('defaultPositionStreamSource('), isEmpty);
    // Without a positionStream, the layer falls back on that source.
    expect(saying('CurrentLocationLayer('), ['lib/widgets/you_are_here.dart']);
    expect(
      File('lib/widgets/you_are_here.dart').readAsStringSync(),
      contains('positionStream: follow.positions'),
    );
  });

  test('the sharing notification says what it is, with the app icon', () {
    final config = LivePosition.sharingNotification;
    expect(config.notificationTitle, 'Sharing your location with command');
    expect(
      config.notificationText,
      'RepLiT sends your position while you respond.',
    );
    expect(config.notificationChannelName, 'Response location');
    expect(config.notificationIcon.name, 'ic_stat_replit');
    expect(config.notificationIcon.defType, 'drawable');
    expect(config.setOngoing, isTrue);
    expect(config.enableWakeLock, isTrue);
    expect(
      File('android/app/src/main/res/drawable/ic_stat_replit.xml').existsSync(),
      isTrue,
    );
    expect(
      File('android/app/src/main/res/raw/keep.xml').readAsStringSync(),
      contains('@drawable/ic_stat_replit'),
      reason: 'looked up by name at run time, so shrinking must keep it',
    );
  });

  test('the manifest still allows a location foreground service', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android.permission.FOREGROUND_SERVICE"'));
    expect(
      manifest,
      contains('android.permission.FOREGROUND_SERVICE_LOCATION"'),
    );
    expect(
      manifest,
      isNot(contains('GeolocatorLocationService" tools:node="remove"')),
    );
  });
}
