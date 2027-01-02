import 'package:flutter/material.dart';

import '../../alerts/phone_alerts.dart';
import '../../models/area_view.dart';
import '../../theme.dart';
import '../../widgets/alerts_off.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/felt.dart';
import '../../widgets/glide_rows.dart';
import '../../widgets/notification_bell.dart';
import 'responder_feed.dart';
import 'responder_incident_screen.dart';
import 'responder_shell.dart';
import 'responder_status.dart';
import '../../widgets/skeleton.dart';
import '../../i18n/i18n.dart';

/// Duty (REPLIT (MAIN) 07 · R01, R02): what needs this unit now.
///
/// Whether the responder's location is going out, their run if they are on
/// one, every live Area their agency sees that they are not on — the newest
/// first and edged for attention, those of other cities that have not alerted
/// this station under a heading of their own (v2.0.13) — and the counters
/// behind the old dashboard. With nothing waiting, the empty state says what
/// will arrive and that the screen can be left.
///
/// R02's "Last run" card needs a list of this responder's past runs, which
/// no endpoint gives, so it is not drawn; the run of this session shows as
/// "Your run" until they go back to duty.
class DutyTab extends StatelessWidget {
  const DutyTab({super.key, required this.feed, required this.shell});

  final ResponderFeed feed;
  final ResponderShellState shell;

  Future<void> _review(BuildContext context, AreaView area) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ResponderIncidentScreen(
          incidentId: area.id,
          myId: feed.myId,
          agency: feed.agency,
          orgId: feed.orgId,
          unit: feed.unit,
          api: feed.api,
          tracker: feed.tracker,
        ),
      ),
    );
    await feed.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([feed, PhoneAlerts.trouble]),
      builder: (context, _) => SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabHeader(
              eyebrow: '${feed.unit} — ${agencyLabel(feed.agency)}',
              title: t('Duty'),
              // Alerts left the bar for Report (v1.12.58): the bell.
              trailing: const NotificationBell(),
            ),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final padding = EdgeInsets.fromLTRB(
      24,
      8,
      24,
      MediaQuery.paddingOf(context).bottom + kScrollFadeEndPadding,
    );
    if (!feed.loaded) {
      return ScrollFade(
        child: ListView(
          padding: padding,
          children: [
            // Figma RES-01 Loading: the sharing line, the heading and two
            // Area cards on their way.
            if (feed.error == null)
              SkeletonList(
                label: t('Loading your incidents…'),
                shapes: const [
                  SkeletonShape.row(),
                  SkeletonShape.row(),
                  SkeletonShape.card(251),
                  SkeletonShape.card(234),
                ],
                gap: 16,
              )
            // RES-01 Error.
            else ...[
              _rule(context),
              const SizedBox(height: 16),
              ListLoadError(onRetry: feed.load, gap: 16),
            ],
          ],
        ),
      );
    }
    final waiting = feed.needsUnit;
    final elsewhere = feed.elsewhere;
    final runId = feed.runId;
    final run = runId == null ? null : feed.byId(runId);
    final sharing = feed.tracker.isSharing;
    return ScrollFade(
      child: PullToRefresh(
        onRefresh: feed.load,
        child: GlideRows(
          ids: [
            ?run?.id,
            for (final a in waiting) a.id,
            for (final a in elsewhere) _elsewhereId(a),
          ],
          child: ListView(
            padding: padding,
            addRepaintBoundaries: false,
            children: [
              if (PhoneAlerts.trouble.value case final trouble?) ...[
                AlertsOff(trouble),
                const SizedBox(height: 16),
              ],
              if (waiting.isEmpty) ...[
                _NothingWaiting(unit: feed.unit, agency: feed.agency),
                const SizedBox(height: 16),
                _sharingAlert(run, sharing),
              ] else ...[
                _sharingAlert(run, sharing),
                const SizedBox(height: 20),
              ],
              if (run != null) ...[
                if (waiting.isEmpty) const SizedBox(height: 20),
                GlideRow(id: 'run', child: SectionHeader(t('Your run'))),
                const SizedBox(height: 12),
                _card(
                  context,
                  run,
                  action: t('Open run'),
                  emphasis: run.live ? AreaEmphasis.live : AreaEmphasis.normal,
                  onTap: () => shell.show(ResponderTab.run),
                ),
                const SizedBox(height: 20),
              ],
              if (waiting.isNotEmpty) ...[
                GlideRow(
                  id: 'waiting',
                  child: SectionHeader(
                    t('Needs a unit'),
                    meta: _incidents(waiting.length),
                  ),
                ),
                const SizedBox(height: 12),
                for (final (i, a) in waiting.indexed) ...[
                  _card(
                    context,
                    a,
                    action: t('Review'),
                    // The newest is the one to look at first.
                    emphasis: i == 0
                        ? AreaEmphasis.attention
                        : AreaEmphasis.normal,
                    onTap: () => _review(context, a),
                  ),
                  const SizedBox(height: 16),
                ],
                GlideRow(id: 'rule', child: _rule(context)),
                const SizedBox(height: 20),
              ],
              if (elsewhere.isNotEmpty) ...[
                if (waiting.isEmpty && run == null) const SizedBox(height: 20),
                GlideRow(
                  id: 'elsewhere',
                  child: ElsewhereHeader(meta: _incidents(elsewhere.length)),
                ),
                const SizedBox(height: 12),
                for (final (i, a) in elsewhere.indexed) ...[
                  _card(
                    context,
                    a,
                    id: _elsewhereId(a),
                    action: t('Review'),
                    onTap: () => _review(context, a),
                  ),
                  SizedBox(height: i == elsewhere.length - 1 ? 20 : 16),
                ],
              ],
              if (feed.stats case final stats?) ...[
                if (waiting.isEmpty && elsewhere.isEmpty && run == null)
                  const SizedBox(height: 20),
                GlideRow(
                  id: 'now',
                  child: SectionHeader(t('Metro Manila now')),
                ),
                const SizedBox(height: 12),
                GlideRow(
                  id: 'counters',
                  child: _Counters(stats: stats),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _incidents(int count) =>
      count == 1 ? t('1 incident') : t('{count} incidents', {'count': count});

  /// Once it alerts this station it is a new row, among those that need a unit.
  static Object _elsewhereId(AreaView a) => ('elsewhere', a.id);

  /// Which incidents come here, and when they may go (Figma RES-01). The frame
  /// says "once your Coordinator or Admin has acknowledged the incident", but a
  /// responder may go at once, and going acknowledges it (v2.0.3).
  Widget _rule(BuildContext context) => Text(
    t('Only incidents that asked for {agency} appear here.', {
      'agency': agencyLabel(feed.agency),
    }),
    style: context.type.detail.copyWith(color: context.pal.label),
  );

  Widget _sharingAlert(AreaView? run, bool sharing) {
    if (sharing) {
      return InlineAlert(
        tone: AlertTone.success,
        title: t('Location sharing is on'),
        body: t('Command sees where you are until the Captain marks fire out.'),
        action: t('Open run'),
        onAction: () => shell.show(ResponderTab.run),
      );
    }
    return InlineAlert(
      title: t('Location sharing is off'),
      body: t('Starts when you tap I am going. Stops at fire out.'),
    );
  }

  Widget _card(
    BuildContext context,
    AreaView a, {
    required String action,
    required VoidCallback onTap,
    Object? id,
    AreaEmphasis emphasis = AreaEmphasis.normal,
  }) {
    final reported = a.reportedAt;
    return GlideRow(
      id: id ?? a.id,
      child: AreaPlace(
        area: a,
        builder: (context, place) => AreaCard(
          status: a.status,
          alarm: a.alarm,
          city: a.elsewhere ? a.inCity : null,
          cautions: Cautions(a, padding: const EdgeInsets.only(top: 6)),
          title: t('Fire report'),
          place: cardPlace(a, place),
          facts: [
            (t('Reports'), '${a.reports}'),
            (t('Confidence'), a.confidence),
            (t('Reported'), reported == null ? '—' : agoText(reported)),
          ],
          action: action,
          onTap: onTap,
          emphasis: emphasis,
        ),
      ),
    );
  }
}

/// R02 — nothing waiting: what will arrive, and that the screen can be left.
class _NothingWaiting extends StatelessWidget {
  const _NothingWaiting({required this.unit, required this.agency});

  final String unit;
  final String? agency;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        children: [
          const IconPlate(AppIcons.inbox),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              t('No incident needs {unit}', {'unit': unit}).toUpperCase(),
              textAlign: TextAlign.center,
              style: context.type.cardTitle,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            PhoneAlerts.trouble.value == null
                ? t(
                    'Incidents that ask for {agencyLabel} arrive here with a '
                    'sound.',
                    {'agencyLabel': agencyLabel(agency)},
                  )
                : t('Incidents that ask for {agencyLabel} appear here.', {
                    'agencyLabel': agencyLabel(agency),
                  }),
            textAlign: TextAlign.center,
            style: context.type.bodySm.copyWith(color: pal.textSoft),
          ),
        ],
      ),
    );
  }
}

/// The counters GET /incidents/stats returns for this agency — the old
/// dashboard's four, read as they are; none is invented.
class _Counters extends StatelessWidget {
  const _Counters({required this.stats});

  final Map<String, dynamic> stats;

  String _n(String key) => '${(stats[key] as num?)?.toInt() ?? '—'}';

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    // The two of a row are as tall as each other, however long a label.
    Widget row(List<Widget> tiles) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: tiles,
      ),
    );
    return Column(
      children: [
        row([
          Expanded(
            child: StatTile(
              value: _n('active_incidents'),
              label: t('Live now'),
              color: pal.live,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: StatTile(
              value: _n('pending_verify'),
              label: t('To verify'),
              color: pal.warn,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        row([
          Expanded(
            child: StatTile(value: _n('units_deployed'), label: t('Units out')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: StatTile(value: _n('units_standby'), label: t('Standby')),
          ),
        ]),
      ],
    );
  }
}
