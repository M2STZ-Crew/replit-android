import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../location/place_names.dart';
import '../models/water_source.dart';
import '../screens/directions_screen.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'felt.dart';
import 'no_emoji.dart';
import 'toast.dart';

/// Water sources from the staff map (v1.12.55, backend v1.12.43; 19 Nov
/// 2026: "From the map").
///
/// A tap on a hydrant, body of water or cistern opens [WaterSourceSheet]
/// (Figma COO-19b): what it is, its status and who last checked it, and what
/// this account may do with it ([WaterPowers]).
/// - **Directions** for every staff member, by car.
/// - **Check this hydrant** for Fire Volunteer and BFP coordinators and
///   responders: Functional or Non-functional, on every map at once. A
///   cistern the same (v2.0.4).
/// - **Edit details** and **Switch off** for their coordinators. These go to
///   an Admin to approve, and the coordinator is told the answer.
///
/// Their coordinators also add one (screens/coordinator/add_water_screen).

/// What the water sheet's buttons lead to.
enum WaterAction { directions, check, edit, switchOff }

/// Opens the sheet for [source] and does what was chosen. Completes with the
/// source's record after a check of it, for the map to draw; null when
/// nothing on the map changed.
Future<Map<String, dynamic>?> openWaterSource(
  BuildContext context, {
  required WaterSource source,
  required WaterPowers powers,
  required ApiClient api,
}) async {
  final action = await showFrameSheet<WaterAction>(
    context,
    builder: (_) => WaterSourceSheet(source: source, powers: powers),
  );
  if (action == null || !context.mounted) return null;
  void done(String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).toast(message, ToastTone.success);
  }

  switch (action) {
    case WaterAction.directions:
      await openRouteToPlace(
        context,
        lat: source.point.latitude,
        lng: source.point.longitude,
        name: source.title,
        kind: source.kind.marker,
      );
    case WaterAction.check:
      final checked = await showFrameSheet<Map<String, dynamic>>(
        context,
        builder: (_) => WaterCheckSheet(source: source, api: api),
      );
      if (checked != null) done(t('Saved. Every map shows it now.'));
      return checked;
    case WaterAction.edit || WaterAction.switchOff:
      final sent = await showFrameSheet<bool>(
        context,
        builder: (_) => action == WaterAction.edit
            ? WaterDetailsSheet(source: source, api: api)
            : SwitchOffSheet(source: source, api: api),
      );
      if (sent ?? false) done(t('Sent to an Admin to approve.'));
  }
  return null;
}

/// A source's state in colour: the word carries the meaning, the tone backs
/// it, as on the map.
Color waterTone(AppPalette pal, WaterSource source) => switch (source.status) {
  WaterStatus.functional => pal.water,
  WaterStatus.nonFunctional => pal.live,
  WaterStatus.unverified => pal.textSoft,
  null => source.accessible ? pal.water : pal.warn,
};

/// "40,000".
String _grouped(int n) =>
    '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// The sheet a tap on a water source opens.
class WaterSourceSheet extends StatelessWidget {
  const WaterSourceSheet({
    super.key,
    required this.source,
    required this.powers,
  });

  final WaterSource source;
  final WaterPowers powers;

  static const _gap = SizedBox(height: 12);
  static const _badge = SizedBox(height: 8);

  @override
  Widget build(BuildContext context) {
    void choose(WaterAction action) => Navigator.of(context).pop(action);
    return SheetFrame(
      children: [
        _titles(context),
        ..._state(context),
        const SizedBox(height: 16),
        AppButton(
          t('Directions'),
          run: true,
          icon: AppIcons.route,
          onPressed: () => choose(WaterAction.directions),
        ),
        if (powers.check && source.kind != WaterKind.water) ...[
          _gap,
          AppButton.secondary(
            _checkWords(source),
            run: true,
            onPressed: () => choose(WaterAction.check),
          ),
        ],
        if (powers.propose) ...[
          _gap,
          AppButton.secondary(
            t('Edit details'),
            run: true,
            onPressed: () => choose(WaterAction.edit),
          ),
          _gap,
          AppButton.danger(
            t('Switch off'),
            run: true,
            onPressed: () => choose(WaterAction.switchOff),
          ),
          _gap,
          Text(
            t('Edits and switching off wait for an Admin to approve.'),
            style: context.type.caption.copyWith(color: context.pal.label),
          ),
        ] else if (!powers.check) ...[
          _gap,
          InlineAlert(
            body: t('View only. Fire Volunteer and BFP teams check it.'),
          ),
        ],
      ],
    );
  }

  Widget _titles(BuildContext context) {
    final code = source.code;
    final title = source.title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(
          // One with no name is titled by what it is; don't say it twice.
          title == source.kind.noun
              ? t('Water resource')
              : [
                  source.kind.noun,
                  if (code != null && code != title) code,
                ].join(' · '),
          color: context.pal.accentInk,
        ),
        const SizedBox(height: 4),
        Semantics(
          header: true,
          child: Text(title.toUpperCase(), style: context.type.cardTitle),
        ),
        const SizedBox(height: 4),
        _address(context),
      ],
    );
  }

  /// Its address on record. Most hydrants came with only their city, so the
  /// phone looks the street up.
  Widget _address(BuildContext context) {
    final style = context.type.bodySm.copyWith(color: context.pal.textSoft);
    final address = source.address;
    if (address != null && address.contains(',')) {
      return Text(address, style: style);
    }
    final at = source.point;
    return FutureBuilder<PlaceName>(
      future: PlaceNames.of(at.latitude, at.longitude),
      builder: (context, snap) => Text(
        snap.data?.line ?? address ?? degrees(at.latitude, at.longitude),
        style: style,
      ),
    );
  }

  /// A hydrant's or a cistern's status, who checked it, when and with what
  /// note; whether a truck can reach a body of water.
  List<Widget> _state(BuildContext context) {
    final pal = context.pal;
    final litres = source.capacityLitres;
    final lines = [
      if (source.status != null) _checked(),
      ?source.note,
      if (source.kind == WaterKind.water) ?source.waterType,
      if (litres != null) t('{n} litres', {'n': _grouped(litres)}),
    ];
    return [
      _gap,
      Align(
        alignment: Alignment.centerLeft,
        child: Tag(source.stateWord, color: waterTone(pal, source), dot: true),
      ),
      for (final line in lines) ...[
        _badge,
        Text(line, style: context.type.caption.copyWith(color: pal.textSoft)),
      ],
    ];
  }

  /// "Checked 2 hours ago by BFP Pasay"; and why an old check no longer
  /// counts.
  String _checked() {
    final at = source.checkedAt;
    if (at == null) return WaterStatus.unverified.meaning;
    final by = source.checkedBy;
    final when = by == null
        ? t('Checked {when}', {'when': tAgo(at)})
        : t('Checked {when} by {by}', {'when': tAgo(at), 'by': by});
    return source.verified
        ? when
        : [when, t('A check counts for 6 months.')].join('. ');
  }
}

String _checkWords(WaterSource source) => source.kind == WaterKind.cistern
    ? t('Check this cistern')
    : t('Check this hydrant');

/// A text box with its label, that drops emoji like every other.
Widget _field(
  BuildContext context, {
  required String label,
  required TextEditingController controller,
  String? hint,
  int maxLength = 200,
  int maxLines = 1,
  bool digits = false,
  ValueChanged<String>? onChanged,
}) => LabeledField(
  label: label,
  builder: (focus) => TextField(
    inputFormatters: [
      const NoEmojiFormatter(),
      if (digits) FilteringTextInputFormatter.digitsOnly,
    ],
    controller: controller,
    focusNode: focus,
    maxLength: maxLength,
    minLines: 1,
    maxLines: maxLines,
    keyboardType: digits ? TextInputType.number : null,
    textCapitalization: digits
        ? TextCapitalization.none
        : TextCapitalization.sentences,
    style: context.type.input,
    decoration: InputDecoration(hintText: hint, counterText: ''),
    onChanged: onChanged,
  ),
);

/// Why the server said no, in words someone can act on.
String waterFailure(Object e) => e is ApiException
    ? e.message
    : t('Could not reach the server. Check your connection and try again.');

/// What someone found when they checked a hydrant or cistern on site. Saved
/// at once; pops the source's new record when it was.
class WaterCheckSheet extends StatefulWidget {
  const WaterCheckSheet({super.key, required this.source, required this.api});

  final WaterSource source;
  final ApiClient api;

  @override
  State<WaterCheckSheet> createState() => _WaterCheckSheetState();
}

class _WaterCheckSheetState extends State<WaterCheckSheet> {
  final TextEditingController _note = TextEditingController();
  WaterStatus? _status;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(WaterStatus status) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final note = _note.text.trim();
      final checked = await widget.api.checkWaterSource(
        widget.source,
        status,
        notes: note.isEmpty ? null : note,
      );
      if (mounted) Navigator.of(context).pop(checked);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = waterFailure(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetFrame(
        children: [
          SheetTitles(
            compact: true,
            gap: 4,
            eyebrow: widget.source.listTitle,
            title: _checkWords(widget.source),
            body: t('Your answer is on every map at once.'),
          ),
          const SizedBox(height: 12),
          for (final (i, s) in WaterStatus.found.indexed) ...[
            if (i > 0) const SizedBox(height: 4),
            SettingOption(
              title: s.word,
              meta: s.meaning,
              selected: s == status,
              onTap: _busy ? null : () => setState(() => _status = s),
            ),
          ],
          const SizedBox(height: 12),
          _field(
            context,
            label: t('What you saw (optional)'),
            controller: _note,
            hint: t('Weak flow at 8 PM'),
            maxLength: 1000,
            maxLines: 3,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FeltProblem(
              _error!,
              child: InlineAlert(tone: AlertTone.danger, body: _error!),
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            status == null
                ? t('Choose a status')
                : t('Save: {status}', {'status': status.word}),
            run: true,
            busy: _busy,
            busyLabel: t('Saving…'),
            onPressed: status == null || _busy ? null : () => _save(status),
          ),
          const SizedBox(height: 12),
          AppButton.secondary(
            t('Cancel'),
            run: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// Switch off: out of use, off every map once an Admin approves, kept on
/// record. They say why, for the Admin to judge; pops true when sent.
class SwitchOffSheet extends StatefulWidget {
  const SwitchOffSheet({super.key, required this.source, required this.api});

  final WaterSource source;
  final ApiClient api;

  @override
  State<SwitchOffSheet> createState() => _SwitchOffSheetState();
}

class _SwitchOffSheetState extends State<SwitchOffSheet> {
  final TextEditingController _why = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.proposeMapChange(
        layerType: widget.source.kind.layerType,
        operation: 'update',
        targetId: widget.source.id,
        proposedData: {'is_active': false},
        reason: _why.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = waterFailure(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _why.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetFrame(
        children: [
          SheetTitles(
            compact: true,
            gap: 4,
            eyebrow: widget.source.listTitle,
            eyebrowColour: context.pal.live,
            title: t('Switch this water source off?'),
            body: t(
              'Once an Admin approves, it leaves every map. It can be '
              'switched back on.',
            ),
          ),
          const SizedBox(height: 16),
          _field(
            context,
            label: t('Why'),
            controller: _why,
            hint: t('Dried up since October'),
            maxLength: 2000,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FeltProblem(
              _error!,
              child: InlineAlert(tone: AlertTone.danger, body: _error!),
            ),
          ],
          const SizedBox(height: 12),
          AppButton.danger(
            ready ? t('Send for approval') : t('Say why to send'),
            run: true,
            busy: _busy,
            busyLabel: t('Sending…'),
            onPressed: !ready || _busy ? null : _send,
          ),
          const SizedBox(height: 12),
          AppButton.secondary(
            t('Cancel'),
            run: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// A source's details, changed. An Admin approves it; pops true when sent.
class WaterDetailsSheet extends StatefulWidget {
  const WaterDetailsSheet({super.key, required this.source, required this.api});

  final WaterSource source;
  final ApiClient api;

  @override
  State<WaterDetailsSheet> createState() => _WaterDetailsSheetState();
}

class _WaterDetailsSheetState extends State<WaterDetailsSheet> {
  WaterKind get _kind => widget.source.kind;
  late final TextEditingController _name = TextEditingController(
    text: widget.source.name,
  );
  late final TextEditingController _code = TextEditingController(
    text: widget.source.code,
  );
  late final TextEditingController _address = TextEditingController(
    text: widget.source.address,
  );
  late final TextEditingController _type = TextEditingController(
    text: widget.source.waterType,
  );
  late final TextEditingController _litres = TextEditingController(
    text: widget.source.capacityLitres?.toString(),
  );
  late final TextEditingController _about = TextEditingController(
    text: widget.source.description,
  );
  late bool _accessible = widget.source.accessible;
  final TextEditingController _why = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _code, _address, _type, _litres, _about, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The fields this kind of source has, as the server names them.
  Map<String, Object?> get _values {
    String? text(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    return switch (_kind) {
      WaterKind.hydrant => {'code': text(_code), 'address': text(_address)},
      WaterKind.water => {
        'name': text(_name),
        'water_type': text(_type),
        'is_accessible': _accessible,
        'description': text(_about),
      },
      WaterKind.cistern => {
        'name': text(_name),
        'code': text(_code),
        'capacity_liters': int.tryParse(_litres.text.trim()),
        'address': text(_address),
        'description': text(_about),
      },
    };
  }

  /// What to send: the fields that differ from the record.
  Map<String, Object?> get _proposed {
    final source = widget.source;
    return {
      for (final e in _values.entries)
        if (e.value != source.row[e.key] &&
            !(e.value == null && source.row[e.key] == '') &&
            // A body of water's access is true unless the record says false.
            !(e.key == 'is_accessible' && e.value == source.accessible))
          e.key: e.value,
    };
  }

  /// A body of water needs its name; a change needs something changed.
  bool get _named => _kind != WaterKind.water || _values['name'] != null;
  bool get _ready => _named && _proposed.isNotEmpty;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final why = _why.text.trim();
      await widget.api.proposeMapChange(
        layerType: _kind.layerType,
        operation: 'update',
        targetId: widget.source.id,
        proposedData: _proposed,
        reason: why.isEmpty ? null : why,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = waterFailure(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    void changed(String _) => setState(() {});
    const gap = SizedBox(height: 16);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetFrame(
        children: [
          SheetTitles(
            compact: true,
            gap: 4,
            eyebrow: widget.source.listTitle,
            title: t('Edit details'),
            body: t('An Admin checks it before it changes the map.'),
          ),
          gap,
          if (_kind != WaterKind.hydrant) ...[
            _field(
              context,
              label: _kind == WaterKind.water
                  ? t('Name')
                  : t('Name (optional)'),
              controller: _name,
              hint: _kind == WaterKind.water ? 'Tripa de Gallina' : null,
              onChanged: changed,
            ),
            gap,
          ],
          if (_kind != WaterKind.water) ...[
            _field(
              context,
              label: t('Code (optional)'),
              controller: _code,
              hint: _kind == WaterKind.hydrant ? 'H-17' : null,
              maxLength: 100,
              onChanged: changed,
            ),
            gap,
          ],
          if (_kind == WaterKind.water) ...[
            _field(
              context,
              label: t('Type (optional)'),
              controller: _type,
              hint: t('River, creek, pond'),
              maxLength: 100,
              onChanged: changed,
            ),
            gap,
            MergeSemantics(
              child: ListRow(
                title: t('Accessible'),
                subtitle: t('A fire truck can reach it'),
                trailing: AppSwitch(
                  value: _accessible,
                  onChanged: (v) => setState(() => _accessible = v),
                ),
                onTap: () => setState(() => _accessible = !_accessible),
              ),
            ),
            gap,
          ],
          if (_kind == WaterKind.cistern) ...[
            _field(
              context,
              label: t('Capacity in litres (optional)'),
              controller: _litres,
              maxLength: 9,
              digits: true,
              onChanged: changed,
            ),
            gap,
          ],
          if (_kind != WaterKind.water) ...[
            _field(
              context,
              label: t('Address (optional)'),
              controller: _address,
              hint: t('Street, barangay, city'),
              maxLength: 500,
              onChanged: changed,
            ),
            gap,
          ],
          if (_kind != WaterKind.hydrant) ...[
            _field(
              context,
              label: t('Description (optional)'),
              controller: _about,
              maxLength: 2000,
              maxLines: 3,
              onChanged: changed,
            ),
            gap,
          ],
          _field(
            context,
            label: t('Note for the Admin (optional)'),
            controller: _why,
            maxLength: 2000,
            maxLines: 3,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            FeltProblem(
              _error!,
              child: InlineAlert(tone: AlertTone.danger, body: _error!),
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            _ready
                ? t('Send for approval')
                : !_named
                ? t('Name it to send')
                : t('Change something to send'),
            run: true,
            busy: _busy,
            busyLabel: t('Sending…'),
            onPressed: !_ready || _busy ? null : _send,
          ),
          const SizedBox(height: 12),
          AppButton.secondary(
            t('Cancel'),
            run: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
