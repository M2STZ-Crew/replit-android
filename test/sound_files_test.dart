import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/i18n/i18n.dart';
import 'package:replit/sound/sound_cues.dart';

/// The recordings as files: what an open app plays (assets/sounds, through
/// SoundCues) and what a closed one plays (res/raw, through the channel the
/// push names). The two must hold the same recording for every sound.
void main() {
  const raw = 'android/app/src/main/res/raw';
  const assets = 'assets/sounds';

  List<int> bytes(String path) => File(path).readAsBytesSync();

  test('every sound has one recording, in the app and for the phone', () {
    for (final sound in SoundCues.categories) {
      final inApp = '$assets/sound_$sound.mp3';
      final forPhone = '$raw/sound_$sound.mp3';
      expect(File(inApp).existsSync(), isTrue, reason: inApp);
      expect(File(forPhone).existsSync(), isTrue, reason: forPhone);
      expect(
        listEquals(bytes(inApp), bytes(forPhone)),
        isTrue,
        reason: '$forPhone must be the same file as $inApp',
      );
    }
  });

  test('the update has one recording per language, in the app and for '
      'the phone', () {
    expect(SoundCues.updateSounds.keys.toSet(), AppLanguage.values.toSet());
    for (final name in SoundCues.updateSounds.values) {
      final inApp = '$assets/$name.mp3';
      final forPhone = '$raw/$name.mp3';
      expect(File(inApp).existsSync(), isTrue, reason: inApp);
      expect(
        listEquals(bytes(inApp), bytes(forPhone)),
        isTrue,
        reason: '$forPhone must be the same file as $inApp',
      );
    }
    expect(
      listEquals(
        bytes('$assets/update_en.mp3'),
        bytes('$assets/update_tl.mp3'),
      ),
      isFalse,
      reason: 'English and Tagalog are two recordings',
    );
  });

  test('the stages of an incident are the five the server names', () {
    // app/integrations/fcm.py STAGE_SOUNDS: verified, on route, arrived,
    // resolved, rejected. Reported has none.
    expect(
      SoundCues.categories.containsAll({
        'verified',
        'on_route',
        'on_scene',
        'fire_out',
        'rejected',
      }),
      isTrue,
    );
    expect(SoundCues.categories.contains('reported'), isFalse);
  });

  test('res/raw holds the recordings', () {
    // Until v1.12.42 this list could not change: a channel made before
    // v1.12.23 held its recording by resource number, and the numbers follow
    // this list alphabetically. v1.12.42 deletes every such channel and makes
    // each sound's channel by name (AlertChannels.kt), so the National ID's
    // two recordings could join it.
    final names = [
      for (final f in Directory(raw).listSync()) f.uri.pathSegments.last,
    ]..sort();
    expect(names, [
      'keep.xml',
      'sound_alarm_raised_en.mp3',
      'sound_alarm_raised_tl.mp3',
      'sound_alarm_request_en.mp3',
      'sound_alarm_request_tl.mp3',
      'sound_barangay.mp3',
      'sound_citizen.mp3',
      'sound_far_en.mp3',
      'sound_far_tl.mp3',
      'sound_fire.mp3',
      'sound_fire_code_en.mp3',
      'sound_fire_code_tl.mp3',
      'sound_fire_out.mp3',
      'sound_id_rejected.mp3',
      'sound_id_verified.mp3',
      'sound_medical.mp3',
      'sound_on_route.mp3',
      'sound_on_scene.mp3',
      'sound_police.mp3',
      'sound_rejected.mp3',
      'sound_verified.mp3',
      'update_en.mp3',
      'update_tl.mp3',
    ]);
    // The release build's shrinker keeps every one (they are named only by
    // the server and the channels).
    final keep = File('$raw/keep.xml').readAsStringSync();
    for (final name in names.where((n) => n.endsWith('.mp3'))) {
      expect(
        keep,
        contains('@raw/${name.replaceAll('.mp3', '')}'),
        reason: '$name must be in keep.xml',
      );
    }
  });

  test('each recording is as long as the app takes it to be', () {
    // An alert waits until the one before has ended (Ringer, v2.0.12): with a
    // wrong length it would be cut off, or the phone silent for too long.
    for (final sound in SoundCues.categories) {
      expect(
        SoundCues.lengthOf(sound).inMilliseconds,
        closeTo(playingTime(bytes('$assets/sound_$sound.mp3')), 2),
        reason: sound,
      );
    }
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    for (final MapEntry(key: language, value: name)
        in SoundCues.updateSounds.entries) {
      LanguageChoice.current.value = language;
      expect(
        SoundCues.lengthOf(SoundCues.update).inMilliseconds,
        closeTo(playingTime(bytes('$assets/$name.mp3')), 2),
        reason: name,
      );
    }
    expect(SoundCues.lengthOf(null), Duration.zero);
  });

  test('each stage of an incident has a recording of its own', () {
    // 9 November: "the phase is on route but the sound is on scene". From
    // 28 Oct sound_on_route.mp3 was a copy of sound_on_scene.mp3, which an
    // exception here let through. The On route recording replaced it, Rejected
    // got its own, and no two stages may share a file again.
    const stages = ['verified', 'on_route', 'on_scene', 'fire_out', 'rejected'];
    final copies = <String>[];
    for (var i = 0; i < stages.length; i++) {
      for (var j = i + 1; j < stages.length; j++) {
        final a = stages[i], b = stages[j];
        if (!listEquals(
          bytes('$assets/sound_$a.mp3'),
          bytes('$assets/sound_$b.mp3'),
        )) {
          continue;
        }
        copies.add('sound_$a.mp3 = sound_$b.mp3');
      }
    }
    expect(copies, isEmpty, reason: 'two stages would sound the same');
  });
}

/// How long an MP3 plays, in milliseconds: its frames, counted.
double playingTime(List<int> file) {
  const rates = {3: 44100, 2: 22050, 0: 11025};
  const speeds = {
    true: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
    false: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  };
  var at = 0;
  // An ID3 tag comes first and says its own length.
  if (String.fromCharCodes(file.take(3)) == 'ID3') {
    at = 10 + (file[6] << 21 | file[7] << 14 | file[8] << 7 | file[9]);
  }
  var seconds = 0.0;
  while (at + 4 <= file.length) {
    final version = file[at + 1] >> 3 & 3;
    final speed = file[at + 2] >> 4;
    final rate = file[at + 2] >> 2 & 3;
    if (file[at] != 0xFF ||
        file[at + 1] & 0xE0 != 0xE0 ||
        file[at + 1] >> 1 & 3 != 1 ||
        version == 1 ||
        speed == 0 ||
        speed == 15 ||
        rate == 3) {
      at++;
      continue;
    }
    final first = version == 3;
    // 44.1, 48 and 32 kHz, halved for each older version.
    final hertz = rates[version]! * const [44100, 48000, 32000][rate] ~/ 44100;
    final samples = first ? 1152 : 576;
    final kbps = speeds[first]![speed];
    seconds += samples / hertz;
    at += samples ~/ 8 * kbps * 1000 ~/ hertz + (file[at + 2] >> 1 & 1);
  }
  return seconds * 1000;
}
