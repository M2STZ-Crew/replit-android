import 'dart:async';

import 'package:flutter/widgets.dart';

import '../alerts/phone_alerts.dart';
import '../i18n/i18n.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';

/// Over a crew's list, why a new incident would not ring on this phone, with
/// the way to change it (v2.0.17).
class AlertsOff extends StatelessWidget {
  const AlertsOff(this.trouble, {super.key});

  final AlertTrouble trouble;

  @override
  Widget build(BuildContext context) {
    final (title, body, action) = switch (trouble) {
      AlertTrouble.off || AlertTrouble.blocked => (
        t('Alerts are off on this phone'),
        t('New incidents do not ring here.'),
        t('Turn on'),
      ),
      AlertTrouble.unreachable => (
        t('This phone cannot get alerts'),
        t('It rings only while RepLiT is open.'),
        null,
      ),
      AlertTrouble.doNotDisturb => (
        t('Do not disturb is on'),
        t('New incidents arrive without a sound.'),
        t('Open settings'),
      ),
      AlertTrouble.silent => (
        t('The sound is off on this phone'),
        t('New incidents arrive without a sound.'),
        t('Open settings'),
      ),
    };
    final heard =
        trouble == AlertTrouble.doNotDisturb || trouble == AlertTrouble.silent;
    return InlineAlert(
      // They still show and, unless "Do not disturb" is on, vibrate.
      tone: heard ? AlertTone.warning : AlertTone.danger,
      icon: AppIcons.notificationsOff,
      title: title,
      body: body,
      action: action,
      onAction: action == null ? null : () => unawaited(PhoneAlerts.fix()),
    );
  }
}
