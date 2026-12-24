import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/ciar_watch.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';
import '../../models/area_view.dart';
import '../../models/ciar.dart';
import '../../models/field_ops.dart' show CiarState;
import '../../theme.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart' show CiarStatusCard;
import '../coordinator/coordinator_shell.dart';
import 'incident_record_screen.dart';

/// Once a team's Post-Incident Report is sent (Figma COO-14 to COO-14c): the
/// report is saved, the CIAR is written from every team's report, and the
/// incident closes when it is attached.
///
/// Each step is what the server says it is, never an invented percentage. The
/// screen follows along by itself ([CiarWatch]) and offers no "try again": the
/// server tries a CIAR it could not write again on its own.
class ReportSentScreen extends StatefulWidget {
  const ReportSentScreen({
    super.key,
    required this.areaId,
    this.designation,
    this.area,
    this.report,
    this.api,
  });

  final String areaId;
  final String? designation;

  /// The incident as the form had it, for its place and what was burning.
  final AreaView? area;

  /// This team's report as the server saved it.
  final Map<String, dynamic>? report;
  final ApiClient? api;

  @override
  State<ReportSentScreen> createState() => _ReportSentScreenState();
}

class _ReportSentScreenState extends State<ReportSentScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  late final CiarWatch _watch = CiarWatch(widget.areaId, api: _api);

  @override
  void initState() {
    super.initState();
    _watch
      ..addListener(() => setState(() {}))
      ..start();
  }

  @override
  void dispose() {
    _watch.dispose();
    super.dispose();
  }

  void _backToQueue() {
    final nav = Navigator.of(context);
    if (!CoordinatorShell.showQueue(nav)) {
      nav.popUntil((route) => route.isFirst);
    }
  }

  void _view() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => IncidentRecordScreen(
        areaId: widget.areaId,
        ciar: _watch.ciar,
        api: _api,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ciar = _watch.ciar;
    final status =
        ciar?.status ??
        widget.report?['area_status'] as String? ??
        widget.area?.status ??
        'post_incident_report';
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: ActionBar(
        edge: false,
        children: [
          AppButton(t('Back to queue'), run: true, onPressed: _backToQueue),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(ciar, closed: status == 'closed'),
            Expanded(
              child: ScrollFade(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    4,
                    24,
                    kScrollFadeEndPadding,
                  ),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: LifecycleChip(status),
                    ),
                    const SizedBox(height: 16),
                    LifecycleRail(status: status),
                    const SizedBox(height: 16),
                    ..._steps(ciar, closed: status == 'closed'),
                    const SizedBox(height: 16),
                    if (ciar != null) ...[
                      CiarStatusCard(
                        state: ciar.state,
                        reference:
                            ciar.reference ??
                            widget.report?['reference'] as String?,
                        noAiKey: ciar.noAiKey,
                        waitingOn: ciar.waitingOn,
                        lockedAt: switch (ciar.lockedAt) {
                          final at? => recordMoment(at),
                          null => null,
                        },
                        onView: _view,
                      ),
                      const SizedBox(height: 16),
                      InlineAlert(body: _note(ciar)),
                    ] else if (_watch.error case final error?)
                      InlineAlert(
                        tone: AlertTone.danger,
                        title: t('Could not check on the CIAR'),
                        body: '${t('Your report is saved.')} $error',
                        action: t('Try again'),
                        onAction: _watch.read,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(Ciar? ciar, {required bool closed}) {
    final area = widget.area;
    final locked = ciar?.lockedAt;
    final sent =
        parseTime(widget.report?['submitted_at']) ?? ciar?.reportSentAt;
    final subtitle = closed && locked != null
        ? t('CIAR attached {time}', {'time': recordMoment(locked)})
        : [
            if (sent != null) t('Sent {time}', {'time': recordMoment(sent)}),
            ?(ciar?.fireType ?? area?.fireType)?.label,
          ].join(' · ');
    Widget header(String eyebrow) => DetailHeader(
      eyebrow: eyebrow,
      title: closed ? t('Incident closed') : t('Report sent'),
      subtitle: subtitle.isEmpty ? null : subtitle,
    );
    if (area == null) {
      return header(
        fireNameOr(ciar?.designation ?? widget.designation, t('Fire')),
      );
    }
    return AreaPlace(
      area: area,
      builder: (context, place) => header(placeEyebrow(area, place)),
    );
  }

  /// Report saved, the CIAR, the incident: 8 px apart (COO-14).
  List<Widget> _steps(Ciar? ciar, {required bool closed}) => [
    ProgressStep(
      state: ProgressState.done,
      title: t('Report saved'),
      detail: t('Scene profile, water, backup, crew and narrative'),
    ),
    const SizedBox(height: 8),
    switch (ciar?.state) {
      null => ProgressStep(
        state: ProgressState.current,
        title: t('Writing the CIAR'),
        detail: t('Checking where it stands'),
      ),
      CiarState.waiting => ProgressStep(
        state: ProgressState.pending,
        title: t('Writing the CIAR'),
        detail: t('Starts once every team has sent its report'),
      ),
      CiarState.generating => ProgressStep(
        state: ProgressState.current,
        title: t('Writing the CIAR'),
        detail: t('Built from your report and the audit log'),
      ),
      CiarState.failed when ciar!.noAiKey => ProgressStep(
        state: ProgressState.pending,
        title: t('No CIAR for this incident'),
        detail: t('This server isn’t set up to write one'),
      ),
      CiarState.failed => ProgressStep(
        state: ProgressState.failed,
        title: t('Writing the CIAR'),
        detail: t('Stopped — your report is safe'),
      ),
      CiarState.ready => ProgressStep(
        state: ProgressState.done,
        title: t('CIAR attached'),
        detail: t('Every organization on this incident can read it'),
      ),
    },
    const SizedBox(height: 8),
    if (closed)
      ProgressStep(
        state: ProgressState.done,
        title: t('Incident closed'),
        detail: t('Moved to your history'),
      )
    else
      ProgressStep(
        state: ProgressState.pending,
        title: t('Incident closes'),
        detail: ciar != null && ciar.noAiKey
            ? t('When every team has sent its report')
            : ciar?.state == CiarState.failed
            ? t('Waits until a CIAR is attached')
            : t('When the CIAR is attached'),
      ),
  ];

  String _note(Ciar ciar) {
    if (ciar.noAiKey) {
      return t(
        'If something in your report is wrong, tell your Admin — they add a '
        'correction to the audit log.',
      );
    }
    if (ciar.state == CiarState.failed) {
      return t(
        'You don’t need to send the report again. RepLiT tries again by '
        'itself every ten minutes, and your Admin can follow it up with the '
        'reference number.',
      );
    }
    return t(
      'The CIAR is written once and never edited. If something in your report '
      'is wrong, tell your Admin — they add a correction to the audit log.',
    );
  }
}
