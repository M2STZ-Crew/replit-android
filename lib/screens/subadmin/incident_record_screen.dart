import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/ciar_watch.dart';
import '../../i18n/i18n.dart';
import '../../models/ciar.dart';
import '../../models/field_ops.dart' show CiarState;
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart' show CiarStatusCard, ciarName;
import '../../widgets/loading.dart';
import '../../widgets/toast.dart';

/// Opens a link outside the app — the phone's browser, which saves the PDF to
/// Downloads. A parameter so tests need no browser.
typedef LinkOpener = Future<bool> Function(Uri uri);

Future<bool> _openInBrowser(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// The incident record (Figma COO-14d): a fire's CIAR, its six parts to read
/// one by one, with any correction an Admin put on record above them. Read
/// only — there is nothing here to edit, for anyone.
///
/// Opened before the CIAR is attached, it says where that stands instead. The
/// PDF is made when it is downloaded, so it has every report sent by then,
/// with or without a CIAR.
class IncidentRecordScreen extends StatefulWidget {
  const IncidentRecordScreen({
    super.key,
    required this.areaId,
    this.ciar,
    this.api,
    this.openLink,
  });

  final String areaId;

  /// What the screen before had read, so this one opens on it.
  final Ciar? ciar;
  final ApiClient? api;
  final LinkOpener? openLink;

  @override
  State<IncidentRecordScreen> createState() => _IncidentRecordScreenState();
}

class _IncidentRecordScreenState extends State<IncidentRecordScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  late final CiarWatch _watch = CiarWatch(
    widget.areaId,
    api: _api,
    ciar: widget.ciar,
  );
  bool _downloading = false;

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

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).toast(message, ToastTone.error);
  }

  /// Ask for a five-minute link, then hand it to the browser, which saves the
  /// PDF to Downloads.
  Future<void> _download() async {
    setState(() => _downloading = true);
    try {
      final link = await _api.getReportLink(widget.areaId);
      final opened = await (widget.openLink ?? _openInBrowser)(link);
      if (!opened) _toast(t('Could not open the browser to download the PDF.'));
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast(t('Could not reach the server. Try again.'));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ciar = _watch.ciar;
    final locked = ciar?.lockedAt;
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: ActionBar(
        edge: false,
        children: [
          AppButton(
            t('Back'),
            run: true,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(
              eyebrow: ciarName(ciar?.reference),
              title: t('Incident record'),
              subtitle: locked == null
                  ? null
                  : t('Locked {time} · read only', {
                      'time': recordMoment(locked),
                    }),
            ),
            Expanded(
              child: ciar == null
                  ? _unread()
                  : ScrollFade(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          24,
                          4,
                          24,
                          kScrollFadeEndPadding,
                        ),
                        children: [
                          ...ciar.state == CiarState.ready
                              ? _record(ciar)
                              : [
                                  CiarStatusCard(
                                    state: ciar.state,
                                    reference: ciar.reference,
                                    noAiKey: ciar.noAiKey,
                                    waitingOn: ciar.waitingOn,
                                  ),
                                ],
                          const SizedBox(height: 16),
                          AppButton.secondary(
                            t('Download PDF'),
                            icon: AppIcons.download,
                            busy: _downloading,
                            busyLabel: t('Downloading…'),
                            onPressed: _downloading ? null : _download,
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

  Widget _unread() => _watch.error == null
      ? const LoadingView()
      : EmptyState(
          title: t('Record unavailable'),
          body: _watch.error!,
          action: AppButton.secondary(t('Try again'), onPressed: _watch.read),
        );

  List<Widget> _record(Ciar ciar) => [
    InlineAlert(
      body: t(
        'Read only. Corrections are added by your Admin as audit entries; the '
        'CIAR never changes.',
      ),
    ),
    for (final c in ciar.corrections) ...[
      const SizedBox(height: 16),
      InlineAlert(
        tone: AlertTone.warning,
        title: switch (c.at) {
          final at? => t('Correction on record · {time}', {
            'time': recordMoment(at),
          }),
          null => t('Correction on record'),
        },
        body: '${c.sentence} ${t('The CIAR below is unchanged.')}',
      ),
    ],
    const SizedBox(height: 16),
    for (final (i, part) in ciar.parts.indexed) ...[
      if (i > 0) const SizedBox(height: 8),
      ListRow(
        key: ValueKey('ciar-${part.key}'),
        leading: IconPlate(_glyph(part.key)),
        title: '${part.numeral} · ${ciarWord(part.title)}',
        subtitle: part.summary,
        chevron: true,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CiarPartScreen(ciar: ciar, part: part),
          ),
        ),
      ),
    ],
  ];

  static IconData _glyph(String key) => switch (key) {
    'timeline' => AppIcons.schedule,
    'scene' => AppIcons.localFireDepartment,
    'evidence' => AppIcons.groups,
    'command' => AppIcons.history,
    'resources' => AppIcons.fireHydrant,
    _ => AppIcons.description,
  };
}

/// One part of a CIAR, in full: its lines as they were locked, or the
/// narrative. The text can be selected and copied, never changed.
class CiarPartScreen extends StatelessWidget {
  const CiarPartScreen({super.key, required this.ciar, required this.part});

  final Ciar ciar;
  final CiarPart part;

  @override
  Widget build(BuildContext context) {
    final locked = ciar.lockedAt;
    final items = [
      if (part.heading != part.title) SectionHeader(ciarWord(part.heading)),
      if (part.rows.isNotEmpty) _Facts(part.rows),
      for (final group in part.groups)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(ciarWord(group.title)),
            if (ciarSub(group.sub) case final sub?) ...[
              const SizedBox(height: 4),
              Text(
                sub,
                style: context.type.detail.copyWith(color: context.pal.label),
              ),
            ],
            const SizedBox(height: 12),
            _Facts(group.rows),
          ],
        ),
      if (part.text case final text?) ...[
        InlineAlert(
          body: t(
            'Written by AI from parts I to V. Check it against them before '
            'relying on it.',
          ),
        ),
        Text(
          text,
          key: const ValueKey('ciar-narrative'),
          style: context.type.body.copyWith(height: 1.5),
        ),
      ],
    ];
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(
              eyebrow: ciarName(ciar.reference),
              title: ciarWord(part.title),
              subtitle: locked == null
                  ? t('Part {numeral}', {'numeral': part.numeral})
                  : t('Part {numeral} · Locked {time}', {
                      'numeral': part.numeral,
                      'time': recordMoment(locked),
                    }),
            ),
            Expanded(
              child: ScrollFade(
                child: SelectionArea(
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      4,
                      24,
                      MediaQuery.paddingOf(context).bottom +
                          kScrollFadeEndPadding,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (_, i) => items[i],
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

/// What is on record, line by line: what it is, and under it what was locked.
class _Facts extends StatelessWidget {
  const _Facts(this.rows);

  final List<CiarRow> rows;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: pal.line)),
              ),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ciarWord(row.label),
                      style: context.type.detail.copyWith(color: pal.label),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      row.text,
                      style: context.type.bodySm.copyWith(
                        color: pal.onBackground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
