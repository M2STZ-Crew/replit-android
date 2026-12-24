import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../api/api_client.dart';
import '../../i18n/i18n.dart';
import '../../location/place_names.dart';
import '../../models/water_source.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart' show ChoiceRow;
import '../../widgets/map_layer_gate.dart';
import '../../widgets/map_layers.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/no_emoji.dart';
import '../../widgets/toast.dart';
import '../../widgets/water_source_sheet.dart';
import '../../widgets/you_are_here.dart';

/// Opens [AddWaterScreen] and says it was sent, when it was.
Future<void> addWaterSource(
  BuildContext context, {
  required ApiClient api,
  required String agency,
  required LatLng start,
  List<WaterSource> existing = const [],
}) async {
  final sent = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => AddWaterScreen(
        api: api,
        agency: agency,
        start: start,
        existing: existing,
      ),
    ),
  );
  if (sent != true || !context.mounted) return;
  ScaffoldMessenger.of(context).toast(
    t('Sent to an Admin to approve. You will be told the answer.'),
    ToastTone.success,
  );
}

/// A new water resource from a Fire Volunteer or BFP coordinator (Figma
/// COO-19e): what it is, its name or code, and where it stands, pinned on a
/// map. An Admin approves it before it is on any map.
///
/// Figma also asks for a starting level. Levels are recorded only by a unit
/// drawing water at a fire, so there is none to set here.
///
/// Pops true once it was sent.
class AddWaterScreen extends StatefulWidget {
  const AddWaterScreen({
    super.key,
    required this.api,
    required this.agency,
    required this.start,
    this.existing = const [],
  });

  final ApiClient api;

  /// "Fire Volunteer", over the title.
  final String agency;

  /// Where the pin stands until they move it.
  final LatLng start;

  /// Drawn on the pin's map, so nobody adds one twice.
  final List<WaterSource> existing;

  @override
  State<AddWaterScreen> createState() => _AddWaterScreenState();
}

class _AddWaterScreenState extends State<AddWaterScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _type = TextEditingController();
  final TextEditingController _litres = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final ScrollController _scroll = ScrollController();
  FocusNode? _nameFocus;

  WaterKind _kind = WaterKind.hydrant;
  late LatLng _point = widget.start;
  bool _pinned = false;
  bool _accessible = true;
  bool _busy = false;

  /// What to fix, under the name.
  String? _wrong;
  String? _refusal;

  @override
  void dispose() {
    for (final c in [_name, _type, _litres, _note]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pin() async {
    FocusScope.of(context).unfocus();
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) =>
            _PinScreen(start: _point, kind: _kind, existing: widget.existing),
      ),
    );
    if (point == null || !mounted) return;
    setState(() {
      _point = point;
      _pinned = true;
      _refusal = null;
    });
  }

  /// What the server stores for this kind. A hydrant has a code and no name.
  Future<Map<String, Object?>> _proposed() async {
    final name = _name.text.trim();
    final type = _type.text.trim();
    // The street under the pin, so a list can tell this one from the next.
    final place = _kind == WaterKind.water
        ? null
        : (await PlaceNames.of(_point.latitude, _point.longitude)).line;
    return {
      'latitude': _point.latitude,
      'longitude': _point.longitude,
      if (name.isNotEmpty) _kind == WaterKind.hydrant ? 'code' : 'name': name,
      'address': ?place,
      if (_kind == WaterKind.water) ...{
        if (type.isNotEmpty) 'water_type': type,
        'is_accessible': _accessible,
      },
      if (_kind == WaterKind.cistern)
        'capacity_liters': ?int.tryParse(_litres.text.trim()),
    };
  }

  Future<void> _send() async {
    if (_kind == WaterKind.water && _name.text.trim().isEmpty) {
      setState(() => _wrong = t('A body of water needs its name.'));
      _nameFocus?.requestFocus();
      return;
    }
    if (!_pinned) return _pin();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _refusal = null;
    });
    try {
      final note = _note.text.trim();
      await widget.api.proposeMapChange(
        layerType: _kind.layerType,
        operation: 'create',
        proposedData: await _proposed(),
        reason: note.isEmpty ? null : note,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _refusal = waterFailure(e);
      });
      // It stands at the top of the form.
      if (_scroll.hasClients) {
        unawaited(
          _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: context.pal.background,
        bottomNavigationBar: ActionBar(
          children: [
            AppButton(
              _pinned ? t('Add water resource') : t('Pin it on the map'),
              run: true,
              busy: _busy,
              busyLabel: t('Sending…'),
              onPressed: _busy ? null : () => unawaited(_send()),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailHeader(
                eyebrow: '${t('Water resources')} · ${widget.agency}',
                title: t('Add a water resource'),
                subtitle: t('It is on every map once an Admin approves it'),
                onBack: () {
                  if (!_busy) Navigator.of(context).maybePop();
                },
              ),
              Expanded(
                child: ScrollFade(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      4,
                      24,
                      kScrollFadeEndPadding,
                    ),
                    children: _form(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _form() {
    const gap = SizedBox(height: 16);
    final pal = context.pal;
    final needsName = _kind == WaterKind.water;
    return [
      if (_refusal case final why?) ...[
        InlineAlert(tone: AlertTone.danger, title: t('Not sent'), body: why),
        gap,
      ],
      SectionHeader(t('Type'), meta: t('Required')),
      gap,
      for (final (i, kind) in WaterKind.values.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        ChoiceRow(
          title: kind.noun,
          icon: kind.marker.glyph,
          tint: pal.info,
          selected: _kind == kind,
          onTap: _busy
              ? null
              : () => setState(() {
                  _kind = kind;
                  _wrong = null;
                }),
        ),
      ],
      gap,
      _field(
        label: needsName ? t('Name') : t('Name or ID (optional)'),
        hint: switch (_kind) {
          WaterKind.hydrant => t('For example, H-112'),
          WaterKind.water => t('For example, Tripa de Gallina'),
          WaterKind.cistern => t('For example, Barangay hall cistern'),
        },
        controller: _name,
        maxLength: _kind == WaterKind.hydrant ? 100 : 200,
        wrong: _wrong,
        onFocus: (focus) => _nameFocus = focus,
        onChanged: (_) {
          if (_wrong != null) setState(() => _wrong = null);
        },
      ),
      gap,
      _location(),
      if (_kind == WaterKind.water) ...[
        gap,
        _field(
          label: t('Type (optional)'),
          hint: t('River, creek, pond'),
          controller: _type,
          maxLength: 100,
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
      ],
      if (_kind == WaterKind.cistern) ...[
        gap,
        _field(
          label: t('Capacity in litres (optional)'),
          hint: t('For example, 40000'),
          controller: _litres,
          maxLength: 9,
          digits: true,
        ),
      ],
      gap,
      _field(
        label: t('Note for the Admin (optional)'),
        controller: _note,
        maxLength: 2000,
        maxLines: 3,
      ),
    ];
  }

  Widget _location() {
    return FutureBuilder<PlaceName>(
      future: _pinned ? PlaceNames.of(_point.latitude, _point.longitude) : null,
      builder: (context, snap) => ListRow(
        leading: const IconPlate(AppIcons.locationOn),
        title: t('Location'),
        subtitle: !_pinned
            ? t('Pin where it stands')
            : t('Pinned at {place}', {
                'place':
                    snap.data?.line ??
                    degrees(_point.latitude, _point.longitude),
              }),
        chevron: true,
        onTap: _busy ? null : _pin,
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    String? hint,
    int? maxLength,
    int maxLines = 1,
    bool digits = false,
    String? wrong,
    ValueChanged<FocusNode>? onFocus,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: label,
          builder: (focus) {
            onFocus?.call(focus);
            return TextField(
              controller: controller,
              focusNode: focus,
              enabled: !_busy,
              inputFormatters: [
                const NoEmojiFormatter(),
                if (digits) FilteringTextInputFormatter.digitsOnly,
              ],
              maxLength: maxLength,
              minLines: 1,
              maxLines: maxLines,
              keyboardType: digits ? TextInputType.number : null,
              textCapitalization: digits
                  ? TextCapitalization.none
                  : TextCapitalization.sentences,
              onChanged: onChanged,
              style: context.type.input,
              decoration: InputDecoration(
                hintText: hint,
                counterText: '',
                // The red edge; the sentence is drawn below, with its icon.
                error: wrong == null ? null : const SizedBox.shrink(),
              ),
            );
          },
        ),
        if (wrong != null) ...[
          const SizedBox(height: 8),
          FieldNote(wrong, wrong: true),
        ],
      ],
    );
  }
}

/// Where the new source stands: the map moves under a pin at its centre.
/// Pops the point.
class _PinScreen extends StatefulWidget {
  const _PinScreen({
    required this.start,
    required this.kind,
    required this.existing,
  });

  final LatLng start;
  final WaterKind kind;
  final List<WaterSource> existing;

  @override
  State<_PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<_PinScreen> {
  final MapController _map = MapController();
  final MapFollow _follow = MapFollow();

  @override
  void dispose() {
    _follow.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: pal.background,
      bottomNavigationBar: ActionBar(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              t('Move the map until the pin is on it.'),
              textAlign: TextAlign.center,
              style: context.type.bodyLarge,
            ),
          ),
          AppButton(
            t('Use this spot'),
            run: true,
            onPressed: () => Navigator.of(context).pop(_map.camera.center),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: widget.start,
                // Close enough to tell one side of a street from the other.
                initialZoom: 18,
                backgroundColor: pal.background,
                interactionOptions: kMapGestures,
                onMapEvent: _follow.onMapEvent,
              ),
              children: [
                MapTiles.layer(light: pal.isLight),
                ZoomGatedMarkers(
                  markers: [
                    for (final s in widget.existing)
                      Marker(
                        point: s.point,
                        width: MapMarker.target,
                        height: MapMarker.target,
                        child: MapMarker(
                          kind: s.kind.marker,
                          label: s.listTitle,
                          muted: s.kind == WaterKind.hydrant && !s.verified,
                        ),
                      ),
                  ],
                ),
                YouAreHereLayer(follow: _follow),
                MapLocationButtons(
                  follow: _follow,
                  alignment: Alignment.topRight,
                  padding: EdgeInsets.only(top: top + 8, right: 24),
                ),
                MapTiles.attribution(),
              ],
            ),
          ),
          const MapVeil(height: 120),
          IgnorePointer(
            child: Center(
              // The pin's point, not its middle, is on the map's centre.
              child: Transform.translate(
                offset: const Offset(0, -20),
                child: Icon(
                  AppIcons.locationOn,
                  size: 44,
                  color: pal.water,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ),
          ),
          Positioned(top: top + 8, left: 24, child: const BackWell()),
        ],
      ),
    );
  }
}
