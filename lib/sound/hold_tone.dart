import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The tone under the SOS button (v2.0.9; 25 Dec 2026: "when the sos button is
/// holding, it has a minimal vibration … with a sound pitch-rising synth
/// tone").
///
/// It climbs for the two seconds of the hold and ends in two bells as the
/// camera opens: one recording, so that the bells come exactly then. Whoever
/// lets go before that stops it.
///
/// A sound of the app itself, not an alert: silent mode and Do Not Disturb
/// keep it quiet, and music plays on under it.
class HoldTone {
  HoldTone._();

  static final HoldTone instance = HoldTone._();

  /// Made by tool/hold_tone.py.
  static const String asset = 'sounds/hold_tone.wav';

  static final AudioContext _ofTheApp = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// For tests: told of the start, the stop and the bells, in place of the
  /// player.
  @visibleForTesting
  static void Function(String what)? onHeard;

  AudioPlayer? _player;
  Future<bool>? _ready;

  /// Whether the button is down: what loads or starts late must not play on.
  bool _wanted = false;

  /// Loads the recording as the page opens, so it starts with the thumb.
  Future<bool> ready() async => onHeard == null && await (_ready ??= _load());

  Future<bool> _load() async {
    try {
      final player = _player ??= AudioPlayer(playerId: 'hold')
        // Nobody follows where it is.
        ..positionUpdater = null;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setAudioContext(_ofTheApp);
      await player.setSource(AssetSource(asset));
      return true;
    } catch (_) {
      // No sound on this device: the vibration and the ring still tell.
      _ready = null;
      return false;
    }
  }

  Future<void> start() async {
    onHeard?.call('start');
    _wanted = true;
    try {
      if (!await ready() || !_wanted) return;
      final player = _player!;
      // The bells of the last one may still ring.
      if (player.state == PlayerState.playing) await player.stop();
      if (_wanted) await player.resume();
    } catch (_) {
      // As above.
    }
  }

  /// Let go before the end.
  Future<void> stop() async {
    onHeard?.call('stop');
    _wanted = false;
    try {
      await _player?.stop();
    } catch (_) {
      // Nothing was playing.
    }
  }

  /// Held to the end: the bells ring out by themselves.
  void ringOut() {
    onHeard?.call('bells');
    _wanted = false;
  }
}
