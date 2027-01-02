import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../location/responder_tracker.dart';
import '../models/area_view.dart';
import 'coordinator_kit.dart';
import 'design.dart';

/// "I can't go" (v2.0.17; backend v1.12.74): taken back until one's own
/// arrival. There was no way to: a fire whose only crew had a flat tyre read
/// "on the way", and nobody else was asked. True only on "I can't go".
Future<bool> confirmCannotGo(BuildContext context, AreaView area) async {
  final yes = await showFrameSheet<bool>(
    context,
    builder: (sheet) => SheetFrame(
      children: [
        SheetTitles(
          eyebrow: LifecycleChip.word(area.status),
          title: t("Can't go to {name}?", {'name': area.name}),
          body: t(
            'Everyone on this fire sees that you are not coming. If nobody '
            'else is going, its stations are alerted again.',
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          t("I can't go"),
          run: true,
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Cancel, go back'),
          onPressed: () => Navigator.of(sheet).pop(false),
        ),
      ],
    ),
  );
  return yes == true;
}

/// In the question before someone goes: they are on another fire, and going to
/// this one takes them off it. Nobody is on the way to two (v2.0.17).
class LeavesAnotherFire extends StatelessWidget {
  const LeavesAnotherFire(this.areaId, {super.key, this.tracker});

  final String areaId;
  final ResponderTracker? tracker;

  @override
  Widget build(BuildContext context) {
    final on = (tracker ?? ResponderTracker.instance).sharingFor.value;
    if (on == null || on == areaId) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: InlineAlert(
        tone: AlertTone.warning,
        title: t('You are on another fire now'),
        body: t('Going to this one takes you off it.'),
      ),
    );
  }
}
