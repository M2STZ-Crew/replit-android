import 'dart:async';

import 'package:flutter/foundation.dart';

import '../i18n/i18n.dart';
import 'api_cache.dart';
import 'api_client.dart';
import 'push_service.dart';
import 'report_queue.dart';
import 'session.dart';
import 'web_only.dart';

/// The app opened without an answer from the server (v2.0.16).
///
/// Without internet the splash stopped at "Could not load your account". The
/// hotlines were all it offered, though the phone had everything a report
/// needs. Now the app opens with the account as the phone last knew it
/// ([remembered]), and this asks the server again behind it until it answers:
///
/// - the same account: the app goes on, and a report that waited goes out;
/// - another role, or something to confirm first: the app starts again from
///   its RoleGate, which knows what to show ([onChanged]);
/// - refused, as when the organization is suspended: the same, and RoleGate
///   says why;
/// - the sign-in is over: [SessionEnd] goes to the sign-in page.
class AccountCheck {
  AccountCheck._();

  static final AccountCheck instance = AccountCheck._();

  /// Starts the app again from RoleGate, with the account when the server gave
  /// one. False when that has to wait: a report is being written, say. Set in
  /// main.dart.
  static bool Function(Map<String, dynamic>? me)? onChanged;

  /// How long one question waits. A server that was asleep takes about half a
  /// minute to wake; the next question finds it awake.
  static const Duration patience = Duration(seconds: 30);

  /// Seconds between two questions; the last stands for all that follow, and
  /// is how often a saved report is tried too.
  static const List<int> _pauses = [3, 5, 5, 10, 15];

  /// How often it looks again while [onChanged] has to wait.
  static const Duration _again = Duration(seconds: 3);

  /// What decides which home an account gets.
  static const List<String> _home = [
    'id',
    'role',
    'agency_type',
    'primary_org_id',
    'is_practice',
    'email_verification_required',
    'phone_verification_required',
  ];

  /// True from a start without an answer until the server has given one.
  final ValueNotifier<bool> waiting = ValueNotifier(false);

  ApiClient? _api;
  Map<String, dynamic> _known = const {};
  int? _session;
  int _questions = 0;

  /// Another one after every [stop]: an answer that comes later is let go.
  /// Until then any question may bring it, also one still on its way when the
  /// next was asked.
  int _turn = 0;
  Timer? _timer;

  /// The account as this phone last knew it, if the app may open with it: one
  /// with a home in the app, and nothing left to confirm before.
  static Map<String, dynamic>? get remembered {
    final me = ApiCache.instance.peek<Map<String, dynamic>>(ApiCache.me);
    if (me == null || me['role'] is! String || WebOnly.account(me)) return null;
    if (me['email_verification_required'] == true) return null;
    if (me['phone_verification_required'] == true) return null;
    return me;
  }

  /// The app opens with [known]. [offline]: the server could not be reached at
  /// all, rather than taking its time or being down.
  void begin(
    ApiClient api,
    Map<String, dynamic> known, {
    required bool offline,
  }) {
    stop();
    _api = api;
    _known = known;
    _session = Session.instance.current;
    _questions = 0;
    ReportQueue.instance.offline.value = offline;
    waiting.value = true;
    offline ? _askLater() : unawaited(ask());
  }

  /// Nothing to ask any more: the server has answered, or somebody signs in.
  void stop() {
    _turn++;
    _timer?.cancel();
    _timer = null;
    waiting.value = false;
    // With a report waiting, its own attempts say whether there is a signal.
    final queue = ReportQueue.instance;
    if (queue.pending.value.isEmpty) queue.offline.value = false;
  }

  void _askLater() {
    final pause = _pauses[_questions.clamp(0, _pauses.length - 1)];
    _questions++;
    _timer?.cancel();
    _timer = Timer(Duration(seconds: pause), ask);
  }

  /// Asks now: the app came back to the front, or it is time. Nothing to do
  /// once the server has answered.
  Future<void> ask() async {
    final api = _api;
    if (!waiting.value || api == null) return;
    // Signed out since, or somebody else is here now.
    if (Session.instance.current != _session) return stop();
    _timer?.cancel();
    final turn = _turn;
    final Map<String, dynamic> me;
    try {
      me = await api.getMe().timeout(patience);
    } on SessionExpiredException {
      if (turn == _turn) stop();
      return;
    } catch (e) {
      if (turn != _turn) return;
      if (noAnswerFrom(e)) {
        // A server that is down has been reached: the phone has a signal.
        ReportQueue.instance.offline.value = e is! ApiException;
        return _askLater();
      }
      stop();
      ReportQueue.instance.offline.value = false;
      if (hasItsOwnPage(e as ApiException)) return;
      return _startAgain(null);
    }
    if (turn != _turn) return;
    if (Session.instance.current != _session) return stop();
    final known = _known;
    stop();
    ReportQueue.instance.offline.value = false;
    if (!WebOnly.account(me)) {
      // Not when it only differs from what was chosen here meanwhile.
      if (me['language'] != known['language']) {
        await LanguageChoice.adopt(me['language']);
      }
      unawaited(PushService.instance.syncForUser());
      unawaited(ReportQueue.instance.flush());
    }
    final same = _home.every((k) => (me[k] ?? false) == (known[k] ?? false));
    if (!same) _startAgain(me);
  }

  void _startAgain(Map<String, dynamic>? me) {
    if (Session.instance.current != _session) return;
    if (onChanged?.call(me) == false) {
      _timer = Timer(_again, () => _startAgain(me));
    }
  }
}
