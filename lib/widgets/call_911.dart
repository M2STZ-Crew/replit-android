import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n/i18n.dart';
import 'toast.dart';

/// Opens the phone's dialer with 911 in it. A call needs less signal than a
/// report does.
Future<void> call911(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (await launchUrl(Uri(scheme: 'tel', path: '911'))) return;
  } catch (_) {
    // Said below.
  }
  messenger.toast(t('Could not open the dialer for 911.'), ToastTone.error);
}
