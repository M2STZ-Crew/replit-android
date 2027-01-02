import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../api/notification_router.dart';
import '../theme.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import '../widgets/felt.dart';
import '../widgets/glide_rows.dart';
import '../widgets/app_icons.dart';
import '../widgets/loading.dart';
import '../i18n/i18n.dart';
import '../widgets/skeleton.dart';
import '../widgets/toast.dart';
import '../widgets/whole_words.dart';

/// Opens what an Alerts row is about; [NotificationRouter] unless a test
/// gives its own.
typedef NotificationOpener =
    Future<bool> Function(
      NavigatorState nav,
      Map<String, dynamic> notification,
    );

/// In-app notification inbox — the history behind the bell.
///
/// Role-scoped server-side: citizens only ever receive fire alerts plus their
/// own incident updates; staff get new fires and alarm types too.
///
/// v1.12.6: a row opens what it is about — the incident, "Do you see it
/// too?", the live tracker, the alarm queue — the same place the push would
/// have opened. Rows with somewhere to go carry a chevron.
///
/// Figma has no frame of this page, so it is built from the parts of those it
/// has: the header, the icon plates and the rows are the same as on the other
/// pages Profile opens. An unread row is tinted in its own tone.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.api,
    this.opener,
    this.staff = false,
  });

  final ApiClient? api;
  final NotificationOpener? opener;

  /// Opened from a staff page: called "Alerts" there, under their header.
  final bool staff;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // The alerts as this phone last saw them (ApiCache, v1.12.42): listed at
    // once, refreshed behind them.
    final cached = ApiCache.instance.peek<List<dynamic>>(
      ApiCache.notifications,
    );
    if (cached != null) {
      _items = cached.cast<Map<String, dynamic>>();
      _loading = false;
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await _api.getNotifications();
      if (!mounted) return;
      setState(() {
        _items = raw.cast<Map<String, dynamic>>();
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException
              ? e.message
              : t('Could not load notifications.');
          _loading = false;
        });
      }
    }
  }

  Future<void> _markAllRead() async {
    await _api.markAllNotificationsRead();
    if (mounted) {
      setState(() {
        _items = [
          for (final n in _items) {...n, 'is_read': true},
        ];
      });
      // So the next visit does not show them unread for a moment.
      ApiCache.instance.put(ApiCache.notifications, _items, onPhone: true);
    }
  }

  static Map<String, dynamic> _data(Map<String, dynamic> n) =>
      (n['data'] as Map?)?.cast<String, dynamic>() ?? const {};

  Future<bool> _route(NavigatorState nav, Map<String, dynamic> n) =>
      NotificationRouter(
        api: _api,
      ).open(nav, type: n['type'] as String?, data: _data(n));

  /// What a row leads to is on its way: a second tap opens nothing more.
  bool _opening = false;

  Future<void> _markRead(String id) async {
    try {
      await _api.markNotificationRead(id);
    } catch (_) {
      // It is unread again with the next look.
    }
  }

  Future<void> _tap(Map<String, dynamic> n) async {
    if (_opening) return;
    final nav = Navigator.of(context);
    if (n['is_read'] != true) {
      // Nobody waits for it: with a weak signal the row did nothing (v2.0.18).
      unawaited(_markRead(n['id'] as String));
      setState(() => n['is_read'] = true);
    }
    if (!canOpen(n['type'] as String?, _data(n))) return;
    _opening = true;
    final bool opened;
    try {
      opened = await (widget.opener ?? _route)(nav, n);
    } finally {
      _opening = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).toast(t('There is nothing to open for this one.'), ToastTone.info);
    }
  }

  /// type → (label, icon, colour)
  (String, IconData, Color) _meta(String type) => switch (type) {
    // A new fire, for staff (v1.12.6).
    'incident_new' => (
      t('New fire'),
      AppIcons.localFireDepartment,
      context.pal.live,
    ),
    'fire_alert' => (
      t('Fire alert'),
      AppIcons.localFireDepartment,
      context.pal.live,
    ),
    // Of their own report, or that the fire near them is out.
    'incident_update' || 'nearby_fire_out' => (
      t('Incident update'),
      AppIcons.campaign,
      context.pal.accent,
    ),
    // No station could be reached, or none has answered (v2.0.17).
    'report_unanswered' => (t('Your report'), AppIcons.call, context.pal.live),
    'responder_dispatch' => (
      t('Dispatched unit'),
      AppIcons.localShipping,
      context.pal.accent,
    ),
    // Admin routed an incident to this team captain's team (v10 §2.6.2).
    'incident_routed' => (
      t('Routed to your team'),
      AppIcons.altRoute,
      context.pal.ok,
    ),
    'alarm_request' => (
      t('Alarm escalation'),
      AppIcons.notificationsActive,
      context.pal.live,
    ),
    'alarm_executed' => (t('Alarm raised'), AppIcons.campaign, context.pal.ok),
    // BFP's answer to the coordinator or responder who asked.
    'alarm_request_answered' => (
      t('BFP answered'),
      AppIcons.campaign,
      context.pal.accent,
    ),
    'national_id_reviewed' => (
      t('National ID'),
      AppIcons.badge,
      context.pal.accent,
    ),
    // "New Update!" (backend v1.12.29): opens Check for updates.
    'app_update' => (t('New update'), AppIcons.download, context.pal.ok),
    _ => (t('Notification'), AppIcons.notifications, context.pal.info),
  };

  String _ago(String? iso) {
    if (iso == null) return '';
    try {
      final d = DateTime.parse(iso).toLocal();
      final diff = DateTime.now().difference(d);
      if (diff.inMinutes < 1) return t('just now');
      if (diff.inMinutes < 60) return t('{n}m ago', {'n': diff.inMinutes});
      if (diff.inHours < 24) return t('{n}h ago', {'n': diff.inHours});
      if (diff.inDays < 7) return t('{n}d ago', {'n': diff.inDays});
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((n) => n['is_read'] != true).length;
    // Nothing is counted until the list is here.
    final eyebrow = _loading || _error != null
        ? null
        : unread == 0
        ? t('Nothing unread')
        : t('{count} unread', {'count': unread});
    final markAll = unread == 0
        ? null
        : TextLink(t('Mark all read'), padding: 0, onTap: _markAllRead);

    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.staff)
              DetailHeader(
                eyebrow: eyebrow,
                title: t('Alerts'),
                trailing: markAll,
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
                child: PageHeader(
                  eyebrow: eyebrow,
                  title: t('Notifications'),
                  trailing: markAll,
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const LoadingView();
    }
    const padding = EdgeInsets.fromLTRB(24, 8, 24, 28);
    if (_error != null) {
      return ListView(
        padding: padding,
        children: [ListLoadError(onRetry: _load)],
      );
    }
    return PullToRefresh(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: padding,
              children: [
                EmptyState(
                  card: true,
                  icon: AppIcons.notifications,
                  title: t('No alerts yet'),
                  body: t('Alerts near you appear here.'),
                ),
              ],
            )
          : GlideRows(
              ids: [for (final n in _items) '${n['id']}'],
              child: ListView.separated(
                padding: padding,
                addRepaintBoundaries: false,
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) =>
                    GlideRow(id: '${_items[i]['id']}', child: _tile(_items[i])),
              ),
            ),
    );
  }

  /// A [ListRow] with what kind of alert it is and when over the title.

  Widget _tile(Map<String, dynamic> n) {
    final pal = context.pal;
    final (label, icon, color) = _meta((n['type'] as String?) ?? '');
    final unread = n['is_read'] != true;

    return Panel(
      onTap: () => _tap(n),
      radius: AppRadius.card,
      color: unread
          ? Color.alphaBlend(color.withValues(alpha: 0.08), pal.surface)
          : pal.surface,
      border: unread ? pal.statusMark(color).withValues(alpha: 0.45) : null,
      // A ListRow's 14 x 12, inside the 1 px edge.
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        children: [
          IconPlate(icon, tint: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Eyebrow(label, color: color)),
                    const SizedBox(width: 8),
                    Text(
                      _ago(n['created_at'] as String?),
                      style: context.type.caption,
                    ),
                    if (unread) ...[
                      const SizedBox(width: 6),
                      LiveDot(color: color, size: 7),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                WholeWords(
                  child: Text(
                    (n['title'] as String?) ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.listTitle,
                  ),
                ),
                const SizedBox(height: 2),
                Text((n['body'] as String?) ?? '', style: context.type.bodySm),
              ],
            ),
          ),
          if (canOpen(n['type'] as String?, _data(n))) ...[
            const SizedBox(width: 12),
            AppIcon(
              AppIcons.chevronRight,
              key: const ValueKey('opens'),
              size: 20,
              color: pal.onBackground,
            ),
          ],
        ],
      ),
    );
  }
}
