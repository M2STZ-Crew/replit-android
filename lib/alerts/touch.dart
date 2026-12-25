import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What a touch feels like (v2.0.9; 25 Dec 2026, answered: "Same feel
/// everywhere"). The same few answers on every page, so the hand learns them:
///
/// - [tick]: a tab, a switch, a choice;
/// - [firm]: a main button;
/// - [sent]: two beats, it went out or was saved;
/// - [problem]: a buzz, it did not.
///
/// And under a button that is held: [hum] while it is, [held] when it was long
/// enough, [hush] when it was let go.
///
/// On Android MainActivity plays them, as touch vibrations: the phone's own
/// touch feedback setting says whether they are felt, and how strongly. An
/// iPhone has haptics of its own for each. (An alert is not a touch: Buzz.)
abstract final class Touch {
  static const MethodChannel _device = MethodChannel('replit/device');

  /// For tests: told of every one, by name.
  @visibleForTesting
  static void Function(String name)? onFelt;

  static void tick() => _feel('tick', HapticFeedback.selectionClick);

  /// [then] with a [tick] before it, for a control that switches or picks
  /// something. Null, for one that is disabled, stays null.
  static VoidCallback? ticks(VoidCallback? then) => then == null
      ? null
      : () {
          tick();
          then();
        };

  static void firm() => _feel('firm', HapticFeedback.mediumImpact);

  static void sent() => _feel('sent', HapticFeedback.successNotification);

  static void problem() => _feel('problem', HapticFeedback.errorNotification);

  static void held() => _feel('held', HapticFeedback.heavyImpact);

  static void _feel(String name, Future<void> Function() iPhone) {
    if (kIsWeb) return;
    onFelt?.call(name);
    unawaited(_play(name, iPhone));
  }

  static Future<void> _play(String name, Future<void> Function() iPhone) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      if (await _ask('touch', {'name': name})) return;
      // An Android before 8, or no vibrator of its own to ask: what the
      // phone does for a key.
      await HapticFeedback.vibrate();
      return;
    }
    await iPhone();
  }

  static Timer? _ticks;

  /// One vibration for as long as a button is held, light at first and
  /// stronger towards the end of [hold] (25 Dec 2026: "when the sos button is
  /// holding, it has a minimal vibration which is called continuous haptic
  /// feedback"). iOS gives apps none, so an iPhone ticks, faster and faster.
  static void hum(Duration hold) {
    if (kIsWeb) return;
    onFelt?.call('hum');
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_ask('hum', {'ms': hold.inMilliseconds}));
      return;
    }
    final clock = Stopwatch()..start();
    void next() {
      final done = clock.elapsedMilliseconds / hold.inMilliseconds;
      if (done >= 1) return;
      unawaited(
        done < 0.6
            ? HapticFeedback.selectionClick()
            : HapticFeedback.lightImpact(),
      );
      _ticks = Timer(Duration(milliseconds: (150 - 90 * done).round()), next);
    }

    _ticks?.cancel();
    next();
  }

  /// Let go before the end.
  static void hush() {
    if (kIsWeb) return;
    onFelt?.call('hush');
    _ticks?.cancel();
    _ticks = null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_ask('hush'));
    }
  }

  static Future<bool> _ask(String method, [Map<String, Object>? about]) async {
    try {
      return await _device.invokeMethod<bool>(method, about) ?? false;
    } catch (_) {
      return false;
    }
  }
}
