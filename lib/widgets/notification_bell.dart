import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../screens/notifications_screen.dart';
import 'app_icons.dart';

/// Figma's Alerts bell (Responder and Coordinator headers): a 48 × 48 Icon
/// button on the surface with a subtle edge, and a 10 px red dot while
/// something is unread — the count is said, not drawn. Tap opens the in-app
/// notification inbox. Polls the unread count every 20 s and refreshes on
/// return. Drop into any top bar.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final ApiClient _api = ApiClient();
  Timer? _timer;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final n = await _api.getUnreadNotificationCount();
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      // leave the last known count
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen(staff: true)),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.control);
    return Semantics(
      button: true,
      label: _unread > 0
          ? '${t('Notifications')}, ${t('{count} unread', {'count': _unread})}'
          : t('Notifications'),
      excludeSemantics: true,
      onTap: _open,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: pal.surface,
              borderRadius: shape,
              child: InkWell(
                borderRadius: shape,
                onTap: _open,
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: shape,
                    border: Border.all(color: pal.line),
                  ),
                  child: Icon(
                    AppIcons.notifications,
                    color: pal.onBackground,
                    size: 24,
                  ),
                ),
              ),
            ),
            if (_unread > 0)
              Positioned(
                left: 31,
                top: 3,
                child: IgnorePointer(
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: pal.statusMark(pal.live),
                      shape: BoxShape.circle,
                      border: Border.all(color: pal.surface, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
