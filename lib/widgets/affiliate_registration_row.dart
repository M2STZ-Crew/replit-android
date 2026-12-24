import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_config.dart';
import '../i18n/i18n.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'toast.dart';

/// "Affiliate registration" on a staff Profile (Figma RES-13, COO-15): the
/// Admin console's public affiliation form, in the phone's browser.
class AffiliateRegistrationRow extends StatelessWidget {
  const AffiliateRegistrationRow({super.key});

  Future<void> _open(BuildContext context) async {
    final url = Uri.parse(ApiConfig.affiliateRegisterUrl);
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No browser to hand it to: say where it is instead.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).toast(
        t('Could not open the page. Visit {url}.', {
          'url': '${url.host}${url.path}',
        }),
        ToastTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListRow(
    leading: const IconPlate(AppIcons.openInNew),
    title: t('Affiliate registration'),
    subtitle: t('Register a new organisation — opens in your browser'),
    chevron: true,
    onTap: () => _open(context),
  );
}
