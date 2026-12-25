import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/i18n.dart';

/// The app's sounds: the alert recordings (v1.12.9: the recordings chosen for
/// the pilot), for a push that arrives while the app is open. The push names
/// its sound in `sound_category` — fire, police, medical, barangay, citizen,
/// or a stage of an incident the resident reported: verified, on_route,
/// on_scene, fire_out, rejected (v1.12.33; it played the general one). With
/// the app closed the phone plays the same recording
/// itself, from that sound's notification channel
/// (android/.../res/raw/`sound_<category>.mp3` — keep them the same as
/// assets/sounds/; test/sound_files_test.dart checks).
///
/// v1.12.42: the National ID's result has its own two (id_verified,
/// id_rejected: "ID VERIFIED", "ID NOT VERIFIED"), and every recording is
/// the one in NOTIFICATION SOUNDS for who hears it.
///
/// v1.12.23: sending a report plays nothing. Reported is the one stage with no
/// sound — the first a resident hears is when the incident is verified — and
/// the cue that played on sending (v10 §2.8's "salamat!", by then a recording
/// in the same voice as the stages) went, with its two switches.
class SoundCues {
  SoundCues._();

  static final SoundCues instance = SoundCues._();

  static const String _fireKey = 'sound.fire_alarm';
  static const String _fireVolumeKey = 'sound.fire_alarm_volume';
  static const Set<String> categories = {
    'fire',
    'police',
    'medical',
    'barangay',
    'citizen',
    'verified',
    'on_route',
    'on_scene',
    'fire_out',
    'rejected',
    'id_verified',
    'id_rejected',
    // v1.12.53: "Fire verified" for a fire farther than 100 m, in the
    // reader's language. The 100 m alert keeps the citizen recording.
    'far_en',
    'far_tl',
    // v2.0.6: a request to BFP for a higher alarm, an alarm that was raised
    // and a fire code that asks for help (FC-6, FC-7, FC-8) each say so, in
    // the reader's language. They played the fire alarm until then.
    'alarm_request_en',
    'alarm_request_tl',
    'alarm_raised_en',
    'alarm_raised_tl',
    'fire_code_en',
    'fire_code_tl',
  };

  static String _spoken(String name) =>
      LanguageChoice.tagalog ? '${name}_tl' : '${name}_en';

  /// A far fire's voice in the app's language (v1.12.53).
  static String get farVoice => _spoken('far');

  /// "Fire escalation request", "Fire escalated" and "Fire code" in the app's
  /// language (v2.0.6).
  static String get alarmRequestVoice => _spoken('alarm_request');
  static String get alarmRaisedVoice => _spoken('alarm_raised');
  static String get fireCodeVoice => _spoken('fire_code');

  /// "New Update!": not an incident's sound but its own recording, in the
  /// app's language (12 November 2026: "update notification sound is in my
  /// downloads ... so put it"; answered: by language). English accounts
  /// hear one, Tagalog accounts the other, from [updateSounds].
  static const String update = 'update';

  /// The update recordings by language: `assets/sounds/<name>.mp3` in the
  /// open app, and `res/raw/<name>.mp3` for the push's channels
  /// (app_update_en_v1, app_update_tl_v1).
  static const Map<AppLanguage, String> updateSounds = {
    AppLanguage.en: 'update_en',
    AppLanguage.tl: 'update_tl',
  };

  /// The staff member's own agency's sound: fire for Fire Volunteers and BFP.
  static String categoryForAgency(String? agency) => switch (agency) {
    'police' => 'police',
    'medical' => 'medical',
    'barangay' => 'barangay',
    _ => 'fire',
  };

  /// Played as a notification, not as media: it follows the phone's
  /// notification volume and stays quiet when the phone is on silent, as the
  /// closed-app notification does.
  static final AudioContext _asNotification = AudioContext(
    android: AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.notificationEvent,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  AudioPlayer? _firePlayer;

  /// Whether alert sounds play in the app (the coordinator's Profile).
  /// With the app closed, the phone's notification channels decide.
  Future<bool> fireAlarmEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_fireKey) ?? true;
  }

  Future<void> setFireAlarmEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_fireKey, value);
  }

  /// The in-app alarm's volume, 0–1, on top of the phone's notification
  /// volume. Zero mutes only this.
  Future<double> fireAlarmVolume() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getDouble(_fireVolumeKey) ?? 1).clamp(0, 1).toDouble();
  }

  Future<void> setFireAlarmVolume(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fireVolumeKey, value.clamp(0, 1).toDouble());
  }

  /// Play one category's recording ([update]: the update's, in the app's
  /// language), unless alert sounds are turned off or at zero. An unknown
  /// category plays nothing. Never throws: a sound that fails to play must
  /// not stop the alert from showing.
  Future<void> playAlert(String? category) async {
    final file = category == update
        ? updateSounds[LanguageChoice.current.value]
        : categories.contains(category)
        ? 'sound_$category'
        : null;
    if (file == null) return;
    try {
      if (!await fireAlarmEnabled()) return;
      final volume = await fireAlarmVolume();
      if (volume <= 0) return;
      final player = _firePlayer ??= AudioPlayer(playerId: 'alert');
      await player.stop();
      await player.setVolume(volume);
      await player.play(AssetSource('sounds/$file.mp3'), ctx: _asNotification);
    } catch (_) {
      // No audio focus, missing codec — the banner still shows.
    }
  }
}
