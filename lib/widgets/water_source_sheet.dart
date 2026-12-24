import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../location/place_names.dart';
import '../models/area_view.dart' show dayText;
import '../models/water_source.dart';
import '../screens/directions_screen.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'field_ops.dart' show WaterLevelBar;
import 'no_emoji.dart';
import 'toast.dart';

/// Water sources from the staff map (v1.12.55, backend v1.12.43; 19 Nov
/// 2026: "From the map").
///
/// A tap on a hydrant, body of water or cistern opens [WaterSourceSheet]
/// (Figma COO-19b, COO-19f): what it is, its status, the levels recorded at
/// it and who last checked it, and what this account may do with it
/// ([WaterPowers]).
/// - **Directions** for every staff member, by car.
/// - **Update status** for Fire Volunteer and BFP coordinators and
///   responders: a hydrant's, on every map at once.
/// - **Edit details** and **Switch off** for their coordinators. These go to
///   an Admin to approve, and the coordinator is told the answer.
///
/// Their coordinators also add one (screens/coordinator/add_water_screen).

/// What the water sheet's buttons lead to.
enum WaterAction { directions, status, edit, switchOff }

/// Opens the sheet for [source] and does what was chosen. Completes true
/// when something was saved or sent, so the map reloads the layer.
Future<bool> openWaterSource(
  BuildContext context, {
  required WaterSource source,
  required WaterPowers powers,
  required ApiClient api,
}) async {
  final action = await showFrameSheet<WaterAction>(
    context,
    builder: (_) => WaterSourceSheet(source: source, powers: powers),
  );
  if (action == null || !context.mounted) return false;
  if (action == WaterAction.directions) {
    await openRouteToPlace(
      context,
      lat: source.point.latitude,
      lng: source.point.longitude,
      name: source.title,
      kind: source.kind.marker,
    );
    return false;
  }
  final done = await showFrameSheet<bool>(
    context,
    builder: (_) => switch (action) {
      WaterAction.status => HydrantStatusSheet(source: source, api: api),
      WaterAction.edit => WaterDetailsSheet(source: source, api: api),
      _ => SwitchOffSheet(source: source, api: api),
    },
  );
  if (done != true) return false;
  if (context.mounted) {
    ScaffoldMessenger.of(context).toast(
      action == WaterAction.status
          ? t('Status saved. It is on every map now.')
          : t('Sent to an Admin to approve. You will be told the answer.'),
      ToastTone.success,
    );
  }
  return true;
}

/// A status's colour: the word carries the meaning, the tone backs it.
Color waterStatusTone(AppPalette pal, WaterStatus status) => switch (status) {
  WaterStatus.operational => pal.ok,
  WaterStatus.nonOperational => pal.live,
  WaterStatus.unknown => pal.muted,
  _ => pal.warn,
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
    final pal = context.pal;
    final hydrant = source.kind == WaterKind.hydrant;
    final note = context.type.caption.copyWith(color: pal.label);
    void choose(WaterAction action) => Navigator.of(context).pop(action);
    return SheetFrame(
      children: [
        _titles(context),
        ..._state(context),
        ..._levels(context),
        const SizedBox(height: 16),
        AppButton(
          t('Directions'),
          run: true,
          icon: AppIcons.route,
          onPressed: () => choose(WaterAction.directions),
        ),
        if (powers.setStatus && hydrant) ...[
          _gap,
          AppButton.secondary(
            t('Update status'),
            run: true,
            onPressed: () => choose(WaterAction.status),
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
            hydrant
                ? t(
                    'Edits and switching off wait for an Admin to approve. '
                    'A status update is on every map at once.',
                  )
                : t('Edits and switching off wait for an Admin to approve.'),
            style: note,
          ),
        ] else if (!powers.setStatus) ...[
          _gap,
          InlineAlert(
            body: t(
              'View only. Fire Volunteer and BFP teams keep it up to date; '
              'any Admin can remove it.',
            ),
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

  /// A hydrant's or a cistern's status, whether it was checked, and by whom;
  /// whether a truck can reach a body of water.
  List<Widget> _state(BuildContext context) {
    final pal = context.pal;
    final caption = context.type.caption.copyWith(color: pal.textSoft);
    final status = source.status;
    final litres = source.capacityLitres;
    final check = source.lastCheck;
    Widget badge(Tag tag) => Align(alignment: Alignment.centerLeft, child: tag);
    // A hydrant nobody has checked says so once: "Not verified", and why.
    final known =
        status != null &&
        (status != WaterStatus.unknown || source.kind != WaterKind.hydrant);
    return [
      if (known) ...[
        _gap,
        badge(Tag(status.word, color: waterStatusTone(pal, status), dot: true)),
      ],
      if (source.kind == WaterKind.hydrant) ...[
        known ? _badge : _gap,
        badge(
          source.verified
              ? Tag(t('Verified'), color: pal.ok)
              : Tag(t('Not verified'), color: pal.muted),
        ),
        // Said by "Last checked" once there are levels.
        if (source.levels.isEmpty) ...[
          _badge,
          Text(
            check == null
                ? t('Not checked on the ground yet')
                : check.by == null
                ? t('Checked {when}', {'when': tAgo(check.at)})
                : t('Checked {when} by {by}', {
                    'when': tAgo(check.at),
                    'by': check.by,
                  }),
            style: caption,
          ),
        ],
      ],
      if (source.kind == WaterKind.water) ...[
        _gap,
        badge(
          Tag(
            source.accessible ? t('Accessible') : t('Restricted'),
            color: source.accessible ? pal.ok : pal.warn,
            dot: true,
          ),
        ),
        if (source.waterType case final type?) ...[
          _badge,
          Text(type, style: caption),
        ],
      ],
      if (litres != null) ...[
        _badge,
        Text(t('{n} litres', {'n': _grouped(litres)}), style: caption),
      ],
    ];
  }

  /// The levels units recorded here at fires: the newest as a bar, when and
  /// by whom, and up to three as a history (Figma COO-19f).
  List<Widget> _levels(BuildContext context) {
    final levels = source.levels;
    if (levels.isEmpty) return const [];
    final check = source.lastCheck!;
    return [
      _gap,
      WaterLevelBar(pct: levels.first.pct),
      _gap,
      ListRow(
        leading: const IconPlate(AppIcons.schedule),
        title: t('Last checked'),
        subtitle: [tAgo(check.at), ?check.by].join(' · '),
      ),
      if (levels.length > 1) ...[
        const SizedBox(height: 8),
        ListRow(
          leading: const IconPlate(AppIcons.history),
          title: t('History'),
          subtitle: [
            for (final l in levels) '${dayText(l.at)} ${l.pct}%',
          ].join(' · '),
        ),
      ],
    ];
  }
}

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

/// Update status: what they found when they checked the hydrant. Saved at
/// once; pops true when it was.
class HydrantStatusSheet extends StatefulWidget {
  const HydrantStatusSheet({
    super.key,
    required this.source,
    required this.api,
  });

  final WaterSource source;
  final ApiClient api;

  @override
  State<HydrantStatusSheet> createState() => _HydrantStatusSheetState();
}

class _HydrantStatusSheetState extends State<HydrantStatusSheet> {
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
      await widget.api.setHydrantStatus(
        widget.source.id,
        status.wire,
        notes: note.isEmpty ? null : note,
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
    final status = _status;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetFrame(
        children: [
          SheetTitles(
            compact: true,
            gap: 4,
            eyebrow: widget.source.listTitle,
            title: t('How is this hydrant?'),
            body: t(
              'Say what you found when you checked it. Everyone on the map '
              'sees it at once, with your organization and the time.',
            ),
          ),
          const SizedBox(height: 12),
          for (final (i, s) in WaterStatus.reportable.indexed) ...[
            if (i > 0) const SizedBox(height: 4),
            SettingOption(
              title: s.word,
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
            InlineAlert(tone: AlertTone.danger, body: _error!),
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
              'Once an Admin approves, it leaves every map. It stays on '
              'record and can be switched back on.',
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
            InlineAlert(tone: AlertTone.danger, body: _error!),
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
            body: t(
              'An Admin checks it before it changes the map, and you are '
              'told the answer.',
            ),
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
            InlineAlert(tone: AlertTone.danger, body: _error!),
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
