import 'package:flutter/material.dart';

import '../api/report_queue.dart';
import '../i18n/i18n.dart';
import 'app_icons.dart';
import 'design.dart';

/// What becomes of a report that is saved on the phone. An iPhone only sends it
/// while the app is open (v2.0.17).
String savedReportText() => ReportQueue.sendsItself
    ? t('Saved on this phone. It sends itself when the signal is back.')
    : t('Saved on this phone. Keep RepLiT open until it is sent.');

/// Where nobody is signed in: a report saved on this phone has not gone out,
/// and does once somebody signs in (v2.0.16). Nothing at all while none waits.
///
/// Without it a person whose sign-in had ended would take their fire for
/// reported.
class SavedReportNote extends StatelessWidget {
  const SavedReportNote({super.key, this.padding = EdgeInsets.zero});

  /// Round the note, and gone with it.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ReportQueue.instance.pending,
    builder: (context, waiting, _) => waiting.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: padding,
            child: StandingNote(
              waiting.length == 1
                  ? t(
                      'Your report is saved on this phone, not sent yet. Sign '
                      'in to send it.',
                    )
                  : t(
                      'Your {n} reports are saved on this phone, not sent '
                      'yet. Sign in to send them.',
                      {'n': waiting.length},
                    ),
              icon: AppIcons.cloudOff,
            ),
          ),
  );
}
