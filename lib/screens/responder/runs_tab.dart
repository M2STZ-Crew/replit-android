import 'dart:async';

import 'package:flutter/material.dart';

import '../../i18n/i18n.dart';
import '../../models/area_view.dart' show clockText;
import '../../models/runs.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/skeleton.dart';
import 'responder_feed.dart';
import 'responder_incident_screen.dart';
import 'responder_shell.dart';
import 'responder_status.dart';

/// Which runs the list shows: Figma RES-12's counted filter.
enum RunsFilter { all, arrived, stoodDown }

/// Runs (Figma 07 · Responder RES-12; server v1.12.56): every run this
/// responder went on, newest first and grouped by month, under this month's
/// counts — how many runs, how many they reached, how many were stood down
/// before they got there. The counts are the filter: Arrived and Stood down
/// narrow the list to those runs.
///
/// It loads when first opened and again whenever the tab is shown, so a run
/// that just ended is already there; pulling down loads it again. A run
/// opens its brief.
class RunsTab extends StatefulWidget {
  const RunsTab({super.key, required this.feed, required this.shell});

  final ResponderFeed feed;
  final ResponderShellState shell;

  @override
  State<RunsTab> createState() => _RunsTabState();
}

class _RunsTabState extends State<RunsTab> {
  RunsSummary? _runs;
  bool _failed = false;
  bool _loading = false;
  RunsFilter _filter = RunsFilter.all;
  late bool _shown = widget.shell.tab == ResponderTab.runs;

  ResponderFeed get feed => widget.feed;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(RunsTab old) {
    super.didUpdateWidget(old);
    final shown = widget.shell.tab == ResponderTab.runs;
    if (shown && !_shown) {
      // Shown again: after this frame, load what changed since.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
    }
    _shown = shown;
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    // Try again shows that it is asking.
    if (_failed) setState(() {});
    try {
      final runs = await feed.api.getMyRuns();
      if (!mounted) return;
      setState(() {
        _runs = runs;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (_runs == null) {
        setState(() => _failed = true);
      } else {
        // The list stays; say this refresh did not reach the server.
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(t("Couldn't load this list"))));
      }
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _open(Run run) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ResponderIncidentScreen(
          incidentId: run.areaId,
          myId: feed.myId,
          agency: feed.agency,
          orgId: feed.orgId,
          unit: feed.unit,
          api: feed.api,
          tracker: feed.tracker,
        ),
      ),
    );
    if (!mounted) return;
    unawaited(feed.load());
    await _load();
  }

  bool _matches(Run run) => switch (_filter) {
    RunsFilter.all => true,
    RunsFilter.arrived => run.arrived,
    RunsFilter.stoodDown => run.stoodDown,
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabHeader(
            eyebrow: '${feed.unit} — ${agencyLabel(feed.agency)}',
            title: t('Runs'),
          ),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final runs = _runs;
    final children = <Widget>[_segments(runs), const SizedBox(height: 12)];
    if (runs == null && !_failed) {
      // Figma RES-12 Loading: the counts keep their places; four rows
      // shimmer where the runs will be.
      children.addAll([
        SkeletonList(label: t('Loading your runs…')),
        const SizedBox(height: 12),
        _footer(context),
      ]);
    } else if (runs == null) {
      // Figma RES-12 Error.
      children.addAll([
        _footer(context),
        const SizedBox(height: 12),
        InlineAlert(
          tone: AlertTone.danger,
          icon: AppIcons.warning,
          title: t("Couldn't load this list"),
          body: t('Check your connection, then try again.'),
        ),
        const SizedBox(height: 12),
        AppButton.secondary(
          t('Try again'),
          key: const ValueKey('runs-retry'),
          run: true,
          busy: _loading,
          onPressed: _loading ? null : () => unawaited(_load()),
        ),
      ]);
    } else {
      final shown = runs.runs.where(_matches).toList();
      if (shown.isEmpty) {
        // Figma RES-12 Empty.
        children.addAll([
          _footer(context),
          const SizedBox(height: 12),
          _empty(),
        ]);
      } else {
        for (final (i, month) in _byMonth(shown).indexed) {
          if (i > 0) children.add(const SizedBox(height: 12));
          children.addAll([
            SectionHeader(
              month.title,
              meta: month.runs.length == 1
                  ? t('1 run')
                  : t('{count} runs', {'count': month.runs.length}),
            ),
            const SizedBox(height: 12),
            for (final run in month.runs) ...[
              _row(context, run),
              const SizedBox(height: 12),
            ],
          ]);
        }
        children.add(_footer(context));
      }
    }
    return ScrollFade(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            24,
            MediaQuery.paddingOf(context).bottom + kScrollFadeEndPadding,
          ),
          children: children,
        ),
      ),
    );
  }

  /// This month's counts, which are also the filter.
  Widget _segments(RunsSummary? runs) {
    Widget segment(
      RunsFilter filter,
      int? count,
      String label,
      SegmentTone tone,
    ) => Expanded(
      child: CountSegment(
        count: count,
        label: label,
        tone: tone,
        selected: _filter == filter,
        onTap: () => setState(() => _filter = filter),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          segment(
            RunsFilter.all,
            runs?.thisMonth,
            t('This month'),
            SegmentTone.attention,
          ),
          const SizedBox(width: 8),
          segment(
            RunsFilter.arrived,
            runs?.arrived,
            t('Arrived'),
            SegmentTone.settled,
          ),
          const SizedBox(width: 8),
          segment(
            RunsFilter.stoodDown,
            runs?.stoodDown,
            t('Stood down'),
            SegmentTone.live,
          ),
        ],
      ),
    );
  }

  /// The runs in months, newest first: "October", then "September".
  List<({String title, List<Run> runs})> _byMonth(List<Run> runs) {
    final months = <({String title, List<Run> runs})>[];
    int? current;
    for (final run in runs) {
      final at = manilaTime(run.dispatchedAt);
      final key = at.year * 12 + at.month;
      if (key != current) {
        months.add((title: monthTitle(at), runs: <Run>[]));
        current = key;
      }
      months.last.runs.add(run);
    }
    return months;
  }

  Widget _row(BuildContext context, Run run) => ListRow(
    leading: IconPlate(AppIcons.localFireDepartment, tint: context.pal.accent),
    title: run.title,
    subtitle: _when(run),
    trailing: RowValue(t(LifecycleChip.word(run.status))),
    onTap: () => unawaited(_open(run)),
  );

  /// "Today, arrived 9:49 AM — Near F. Victor Street", "8 October — stood
  /// down before arrival".
  String _when(Run run) {
    final day = runDay(manilaTime(run.dispatchedAt));
    final near = runNear(run);
    final tail = near.isEmpty ? '' : ' — $near';
    final arrived = run.arrivedAt;
    final String line;
    if (arrived != null) {
      line =
          t('{day}, arrived {time}', {
            'day': day,
            'time': clockText(manilaTime(arrived)),
          }) +
          tail;
    } else if (run.stoodDown) {
      line = t('{day} — stood down before arrival', {'day': day});
    } else {
      line = t('{day}, on the way', {'day': day}) + tail;
    }
    return run.isPractice ? t('Practice · {line}', {'line': line}) : line;
  }

  Widget _empty() => switch (_filter) {
    RunsFilter.all => EmptyState(
      card: true,
      title: t('No runs yet'),
      body: t('Runs you go on appear here.'),
    ),
    RunsFilter.arrived => EmptyState(
      card: true,
      title: t('No arrivals yet'),
      body: t('Runs where you reached the scene appear here.'),
    ),
    RunsFilter.stoodDown => EmptyState(
      card: true,
      title: t('No stand-downs'),
      body: t('Runs that ended before you arrived appear here.'),
    ),
  };

  Widget _footer(BuildContext context) => Text(
    t(
      'Every status you set is kept in the audit log with your role and agency at the time.',
    ),
    style: context.type.meta.copyWith(color: context.pal.label),
  );
}
