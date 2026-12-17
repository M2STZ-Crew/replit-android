import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../i18n/i18n.dart';
import '../../models/area_view.dart';
import '../../models/field_ops.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart' show showDeclineConfirm;
import '../../widgets/no_emoji.dart';
import '../quick_photo_screen.dart';

/// Opens the decline report for [area] (Figma J4). Completes with true only
/// once the incident is declined and its unit has pressed Back to Duty.
Future<bool> openDeclineReport(
  BuildContext context, {
  required AreaView area,
  required ApiClient api,
  String? street,
  String? place,
}) async {
  final declined = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => DeclineReportScreen(
        area: area,
        api: api,
        street: street,
        place: place,
      ),
    ),
  );
  return declined ?? false;
}

/// J4 — declined on scene (Figma RES-15, 15v, 16 and 17): what a fire team
/// found instead of a fire, sent as the decline report. It closes the
/// incident as no emergency; no post-incident report or CIAR follows.
///
/// RES-15 is the form. Sending it with a part missing shows RES-15v; a whole
/// form asks RES-16 (final, so the button is the red one); the server's yes
/// turns this screen into RES-17, the receipt, and its Back to Duty pops
/// with true.
class DeclineReportScreen extends StatefulWidget {
  const DeclineReportScreen({
    super.key,
    required this.area,
    required this.api,
    this.street,
    this.place,
  });

  final AreaView area;
  final ApiClient api;

  /// "F. Victor Street": the eyebrows' "Near F. Victor Street".
  final String? street;

  /// "F. Victor Street, Barangay 76": the header's address line.
  final String? place;

  @override
  State<DeclineReportScreen> createState() => _DeclineReportScreenState();
}

class _DeclineReportScreenState extends State<DeclineReportScreen> {
  final _narrative = TextEditingController();
  final _scroll = ScrollController();
  final DateTime _opened = DateTime.now();
  DeclineCategory? _category;
  Uint8List? _photo;

  /// Sent once with a part missing: the form says which (RES-15v).
  bool _tried = false;
  bool _sending = false;

  /// The report the server kept: the receipt (RES-17).
  DeclineReport? _sent;

  @override
  void dispose() {
    _narrative.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _where => switch (widget.street) {
    final street? => t('Near {street}', {'street': street}),
    null => widget.area.name,
  };

  /// The server asks for at least three letters ("a few words").
  bool get _hasNarrative => _narrative.text.trim().length >= 3;

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _takePhoto() async {
    final bytes = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => QuickPhotoScreen(title: t('What you found')),
      ),
    );
    if (bytes != null && mounted) setState(() => _photo = bytes);
  }

  Future<void> _send() async {
    final category = _category;
    if (category == null || !_hasNarrative) {
      setState(() => _tried = true);
      if (_scroll.hasClients) {
        unawaited(
          _scroll.animateTo(
            0,
            duration: Motion.of(context).state,
            curve: Motion.standard,
          ),
        );
      }
      return;
    }
    final yes = await showDeclineConfirm(context, where: _where);
    if (yes != true || !mounted) return;
    final narrative = _narrative.text.trim();
    setState(() => _sending = true);
    try {
      final detail = await widget.api.declineIncident(
        widget.area.id,
        category: category.wire,
        narrative: narrative,
        photoBytes: _photo,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent =
            DeclineReport.fromJson(detail['decline']) ??
            DeclineReport(
              category: category,
              narrative: narrative,
              hasPhoto: _photo != null,
              declinedAt: DateTime.now(),
            );
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _toast(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _toast(t('Could not send the decline report. Check your connection.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return PopScope(
      canPop: !_sending && sent == null,
      onPopInvokedWithResult: (didPop, _) {
        // On the receipt, back is Back to Duty: the incident is over.
        if (!didPop && sent != null) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        backgroundColor: context.pal.background,
        bottomNavigationBar: sent == null
            ? ActionBar(
                children: [
                  AppButton(
                    t('Send decline report'),
                    run: true,
                    busy: _sending,
                    onPressed: _sending ? null : _send,
                  ),
                ],
              )
            : Padding(
                padding: EdgeInsets.fromLTRB(24, 12, 24, 16 + inset),
                child: AppButton(
                  t('Back to duty'),
                  run: true,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
        body: SafeArea(
          bottom: false,
          child: sent == null ? _form() : _receipt(sent),
        ),
      ),
    );
  }

  // ------------------------------------------------ RES-15 / 15v the form ---
  Widget _form() {
    final pal = context.pal;
    final noCategory = _tried && _category == null;
    final noNarrative = _tried && !_hasNarrative;
    final missing = (noCategory ? 1 : 0) + (noNarrative ? 1 : 0);
    final street = widget.street;
    final photo = _photo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader(
          eyebrow: t('{where} — declined on scene', {'where': _where}),
          title: t('What did you find?'),
          subtitle: [?widget.place, clockText(_opened)].join(' · '),
          onBack: _sending ? null : () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: ScrollFade(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                if (missing > 0)
                  InlineAlert(
                    tone: AlertTone.danger,
                    icon: AppIcons.warning,
                    title: missing == 2
                        ? t('Two things are missing')
                        : t('One thing is missing'),
                    body: missing == 2
                        ? t(
                            'Pick a category and say what you found, then '
                            'send the report.',
                          )
                        : noCategory
                        ? t('Pick a category, then send the report.')
                        : t('Say what you found, then send the report.'),
                  )
                else
                  InlineAlert(
                    title: street == null
                        ? t('This closes {name} as no emergency', {
                            'name': widget.area.name,
                          })
                        : t(
                            'This closes the fire near {street} as no '
                            'emergency',
                            {'street': street},
                          ),
                    body: t(
                      'No post-incident report or CIAR. The decline report '
                      'stays in the audit log.',
                    ),
                  ),
                const SizedBox(height: 16),
                SectionHeader(
                  t('Decline category'),
                  meta: noCategory ? t('Pick one') : t('Required'),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in DeclineCategory.values)
                      PickChip(
                        label: t(c.label),
                        selected: _category == c,
                        onTap: _sending
                            ? () {}
                            : () => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionHeader(
                  t('What did you find instead?'),
                  meta: t('Required'),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: t('Describe it in a sentence'),
                  builder: (focus) => TextField(
                    controller: _narrative,
                    focusNode: focus,
                    enabled: !_sending,
                    inputFormatters: const [NoEmojiFormatter()],
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    style: context.type.input,
                    onChanged: (_) {
                      if (_tried) setState(() {});
                    },
                    decoration: InputDecoration(
                      counterText: '',
                      constraints: const BoxConstraints(minHeight: 128),
                      // The red edge; the sentence is drawn below, with its
                      // icon (Text field, State=Error).
                      error: noNarrative ? const SizedBox.shrink() : null,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (noNarrative)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          AppIcons.warning,
                          size: 14,
                          color: pal.live,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t('Say what you found — a few words is enough.'),
                          style: context.type.detail.copyWith(color: pal.live),
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    t('Every organisation that saw this incident can read it.'),
                    style: context.type.detail.copyWith(color: pal.label),
                  ),
                const SizedBox(height: 16),
                SectionHeader(t('Photo'), meta: t('Optional')),
                const SizedBox(height: 12),
                ListRow(
                  leading: photo == null
                      ? const IconPlate(AppIcons.photoCamera)
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            photo,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          ),
                        ),
                  title: photo == null ? t('Add a photo') : t('Photo added'),
                  subtitle: photo == null
                      ? t('Shows what you found on scene')
                      : t('Tap to take it again'),
                  chevron: true,
                  onTap: _sending ? null : _takePhoto,
                ),
                if (photo != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextLink(
                      t('Remove the photo'),
                      onTap: () {
                        if (!_sending) setState(() => _photo = null);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------- RES-17 the receipt ---
  Widget _receipt(DeclineReport sent) {
    final at = sent.declinedAt ?? DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader(
          eyebrow: t('{where} — declined {time}', {
            'where': _where,
            'time': clockText(at),
          }),
          title: t('Closed — no fire found'),
          subtitle: widget.place,
          onBack: () => Navigator.of(context).pop(true),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              const LifecycleRail(status: 'declined'),
              const SizedBox(height: 16),
              InlineAlert(
                tone: AlertTone.success,
                icon: AppIcons.check,
                title: t('Decline report saved'),
                body: t(
                  'No post-incident report is needed. The report is '
                  'permanent in the audit log.',
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(
                t('Decline report'),
                meta: t('Sent by you · {time}', {'time': clockText(at)}),
              ),
              const SizedBox(height: 12),
              ListRow(
                title: t('Category'),
                trailing: RowValue(t(sent.category.label)),
              ),
              const SizedBox(height: 16),
              ListRow(title: t('What you found'), subtitle: sent.narrative),
              const SizedBox(height: 16),
              ListRow(
                title: t('Photo'),
                trailing: RowValue(
                  sent.hasPhoto ? t('Added') : t('None added'),
                ),
              ),
              const SizedBox(height: 16),
              ListRow(
                title: t('Residents told'),
                trailing: RowValue(t('No emergency found')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
