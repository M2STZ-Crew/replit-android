import 'dart:async';

import 'package:flutter/material.dart';

import '../alerts/app_start.dart';
import '../api/api_client.dart';
import '../api/push_service.dart';
import '../i18n/i18n.dart';
import '../location/responder_tracker.dart';
import '../models/active_report.dart';
import '../tutorial/practice.dart';
import '../widgets/staff_shell.dart' show StaffAccount;
import 'login_screen.dart';
import 'role_gate.dart';

/// The app from its first page again, whatever was open (v2.0.16): for a
/// sign-in that is over (SessionEnd), and for an account that is not what the
/// phone remembered (AccountCheck). Each is false when that has to wait.
abstract final class StartOver {
  /// What nothing may be opened over: a report being written, or the
  /// tutorial, whose guide lies on top of every page.
  static bool get _taken => ReportComposer.active || Practice.session != null;

  /// To the sign-in page, which says why. While the app is starting, its own
  /// pages see to that. [now]: the report being written is saved.
  static bool signIn({required bool now}) {
    if (LoginScreen.isShowing || ApiClient.isElsewhere) return true;
    if (!now && (AppStart.going || _taken)) return false;
    // Not sharing, or no location service: nothing to stop.
    unawaited(ResponderTracker.instance.stop().catchError((_) {}));
    return _open(
      () => LoginScreen(notice: t('Your session has ended. Sign in again.')),
    );
  }

  /// To the home of [me], or what it has to confirm first. Null: the server
  /// refused the account, and RoleGate asks again to say why.
  static bool account(Map<String, dynamic>? me) =>
      !_taken && _open(() => RoleGate(initialMe: me));

  static bool _open(Widget Function() page) {
    final nav = PushService.navigatorKey.currentState;
    if (nav == null) return false;
    StaffAccount.current = null;
    unawaited(
      nav.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => page()),
        (route) => false,
      ),
    );
    return true;
  }
}
