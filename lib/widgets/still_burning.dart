import 'dart:async';

import 'package:flutter/material.dart';

import '../alerts/app_start.dart';
import '../api/push_service.dart';
import '../api/report_queue.dart';
import '../i18n/i18n.dart';
import '../models/active_report.dart';
import '../models/area_view.dart' show whenText;
import '../tutorial/practice.dart';
import 'motion.dart';

/// "Is it still burning?" (v2.0.17): a saved report that waited for more than
/// an hour could go out now, and every station would take it for a fire that
/// has just started.
abstract final class StillBurning {
  static bool _open = false;
  static Timer? _later;

  /// Asks as soon as it may, over whatever page is open: not while the app is
  /// starting, a new report is being written, or the tutorial is on. Closed
  /// without an answer, it asks again when the app comes back to the front.
  static Future<void> offer() async {
    _later?.cancel();
    await AppStart.home;
    final report = ReportQueue.instance.asks.value;
    if (report == null || _open) return;
    final nav = PushService.navigatorKey.currentState;
    if (nav == null ||
        !nav.mounted ||
        ReportComposer.active ||
        Practice.session != null) {
      _later = Timer(const Duration(seconds: 3), offer);
      return;
    }
    await ask(nav.context, report);
  }

  static Future<void> ask(BuildContext context, QueuedReport report) async {
    if (_open) return;
    _open = true;
    final bool? burning;
    try {
      burning = await showAppDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('Is it still burning?')),
          content: Text(
            t('Your report from {when} could not be sent.', {
              'when': whenText(report.queuedAt),
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t('No, delete it')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t('Yes, send it')),
            ),
          ],
        ),
      );
    } finally {
      _open = false;
    }
    if (burning == null) return;
    await answer(report, burning: burning);
  }

  static Future<void> answer(QueuedReport report, {required bool burning}) =>
      burning
      ? ReportQueue.instance.confirm(report)
      : ReportQueue.instance.discard(report);

  @visibleForTesting
  static void reset() {
    _later?.cancel();
    _later = null;
    _open = false;
  }
}
