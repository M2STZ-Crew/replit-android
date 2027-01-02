import 'package:flutter/widgets.dart';

import '../api/last_answer.dart';
import '../i18n/i18n.dart';
import '../models/area_view.dart' show clockText;
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';

/// "No connection since 2:32 PM." (v2.0.17): what this page shows is from
/// then.
String noConnectionSince(DateTime at) =>
    t('No connection since {time}.', {'time': clockText(at)});

/// That line over a page that reads itself again and again; nothing at all
/// while it is answered ([lostSince], from LastAnswer).
class NoConnection extends StatelessWidget {
  const NoConnection(
    this.lostSince, {
    super.key,
    this.padding = EdgeInsets.zero,
  });

  final DateTime? lostSince;

  /// Round the line, and gone with it.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => switch (lostSince) {
    null => const SizedBox.shrink(),
    final at => Padding(
      padding: padding,
      child: StandingNote(
        '${noConnectionSince(at)} ${t('This page is from then.')}',
        icon: AppIcons.cloudOff,
      ),
    ),
  };
}

/// The same on a crew's pages, where it can cost a life: over their tabs, and
/// on top of a fire they opened ([CrewLine]).
class CrewOffline extends StatelessWidget {
  const CrewOffline({super.key, this.says, this.padding = EdgeInsets.zero});

  /// What it means on this page; that the page stands still, when not given.
  final String? says;

  /// Round the line, and gone with it.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: CrewLine.lostSince,
    builder: (context, lost, _) => lost == null
        ? const SizedBox.shrink()
        : Padding(
            padding: padding,
            child: InlineAlert(
              tone: AlertTone.warning,
              icon: AppIcons.cloudOff,
              title: t('No connection since {time}', {'time': clockText(lost)}),
              body: says ?? t('This page is from then.'),
            ),
          ),
  );
}
