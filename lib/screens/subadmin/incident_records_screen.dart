import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';
import '../../models/area_view.dart';
import '../../models/runs.dart' show manilaTime;
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/loading.dart';
import 'incident_record_screen.dart';

/// Every fire this coordinator's teams reported on, newest first, and where
/// its CIAR stands. It was the list of AI summaries (v1.12.5); each one is
/// now the last part of a CIAR.
///
/// While one is being written the list looks again by itself, a few times.
class IncidentRecordsScreen extends StatefulWidget {
  const IncidentRecordsScreen({super.key, this.api, this.openLink});

  final ApiClient? api;
  final LinkOpener? openLink;

  @override
  State<IncidentRecordsScreen> createState() => _IncidentRecordsScreenState();
}

class _IncidentRecordsScreenState extends State<IncidentRecordsScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  List<Map<String, dynamic>>? _items;
  String? _error;

  Timer? _recheck;
  int _rechecks = 0;
  static const _recheckEvery = Duration(seconds: 10);
  static const _maxRechecks = 6;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _recheck?.cancel();
    super.dispose();
  }

  Future<void> _refresh() {
    _rechecks = 0;
    return _load();
  }

  Future<void> _load() async {
    _recheck?.cancel();
    try {
      final rows = await _api.getAiSummaries();
      if (!mounted) return;
      setState(() {
        _items = rows.whereType<Map<String, dynamic>>().toList();
        _error = null;
      });
      if (_items!.any((i) => i['state'] == 'writing') &&
          _rechecks < _maxRechecks) {
        _rechecks++;
        _recheck = Timer(_recheckEvery, _load);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = t('Check your connection and try again.'));
      }
    }
  }

  Future<void> _open(Map<String, dynamic> item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncidentRecordScreen(
          areaId: '${item['area_id']}',
          api: _api,
          openLink: widget.openLink,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pal.background,
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(eyebrow: t('Account'), title: t('Incident records')),
          Expanded(child: _body()),
        ],
      ),
    ),
  );

  Widget _body() {
    final items = _items;
    if (items == null) {
      return _error == null
          ? const LoadingView()
          : EmptyState(
              title: t('Records unavailable'),
              body: _error!,
              action: AppButton.secondary(t('Try again'), onPressed: _refresh),
            );
    }
    if (items.isEmpty) {
      return EmptyState(
        icon: AppIcons.description,
        title: t('No incident records yet'),
        body: t(
          'A fire is listed here once a team has sent its Post-Incident '
          'Report.',
        ),
      );
    }
    return RefreshIndicator(
      color: context.pal.accent,
      onRefresh: _refresh,
      child: ScrollFade(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            24,
            4,
            24,
            MediaQuery.paddingOf(context).bottom + kScrollFadeEndPadding,
          ),
          children: [
            SectionHeader(
              t('On record'),
              meta: t('{count} shown', {'count': items.length}),
            ),
            const SizedBox(height: 12),
            for (final item in items) ...[
              _RecordRow(item, onTap: () => _open(item)),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            InlineAlert(
              body: t(
                'The CIAR of a fire is written once every team that joined has '
                'sent its Post-Incident Report. Nobody can edit it.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One fire: its name, where its CIAR stands, when it was and who reported.
class _RecordRow extends StatelessWidget {
  const _RecordRow(this.item, {required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final waiting = (item['pir_waiting'] as num?)?.toInt() ?? 0;
    final (plate, standing) = switch (item['state']) {
      'ready' => (IconPlate(AppIcons.description, tint: pal.ok), null),
      'writing' => (const IconPlate(AppIcons.schedule), t('Writing the CIAR')),
      'waiting' => (
        const IconPlate(AppIcons.schedule),
        switch (waiting) {
          0 => t('Waiting for the other teams'),
          1 => t('Waiting for 1 more report'),
          _ => t('Waiting for {count} more reports', {'count': waiting}),
        },
      ),
      _ => (const IconPlate(AppIcons.description), t('No CIAR')),
    };
    final reported =
        parseTime(item['reported_at']) ?? parseTime(item['last_filed_at']);
    // The Philippine day, as on the record itself.
    final at = reported == null ? null : manilaTime(reported);
    final teams = [
      for (final team in (item['teams'] as List?) ?? const [])
        if (team is String && team.isNotEmpty) team,
    ];
    return ListRow(
      leading: plate,
      title: fireNameOr(item['designation'] as String?, t('Incident')),
      subtitle: [
        ?standing,
        if (at != null) '${dayText(at)} ${at.year}',
        ...teams,
      ].join(' · '),
      chevron: true,
      onTap: onTap,
    );
  }
}
