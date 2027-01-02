import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../screens/call_screen.dart';
import 'app_icons.dart';
import 'call_911.dart';
import 'design.dart';

/// "Call 911" and "Hotlines", side by side: on the pages of a report when the
/// camera or the place is missing (v2.0.17). The hotlines open over the page,
/// and Back comes back to it.
class CallForHelp extends StatelessWidget {
  const CallForHelp({super.key, this.height = 48});

  final double height;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      // "Tumawag sa 911" in one line on a narrow phone.
      Expanded(
        flex: 3,
        child: AppButton.danger(
          t('Call 911'),
          height: height,
          icon: AppIcons.call,
          onPressed: () => call911(context),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: AppButton.secondary(
          t('Hotlines'),
          height: height,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const CallScreen(guest: true),
            ),
          ),
        ),
      ),
    ],
  );
}
