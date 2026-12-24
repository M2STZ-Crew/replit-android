import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'you_are_here.dart' show MapControlButton;

/// One layer a map can show, as [MapLayersButton] lists it.
typedef MapLayerChoice = ({String key, String label, IconData glyph});

/// "Map layers" over a map (Figma COO-08): every layer with its switch, for
/// the ones the chips have no room to show at once.
class MapLayersButton extends StatelessWidget {
  const MapLayersButton({
    super.key,
    required this.layers,
    required this.isOn,
    required this.onToggle,
  });

  final List<MapLayerChoice> layers;
  final bool Function(String key) isOn;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => MapControlButton(
    label: t('Map layers'),
    onTap: () => showFrameSheet<void>(
      context,
      builder: (_) =>
          _MapLayersSheet(layers: layers, isOn: isOn, onToggle: onToggle),
    ),
    child: AppIcon(AppIcons.layers, size: 24, color: context.pal.onBackground),
  );
}

class _MapLayersSheet extends StatefulWidget {
  const _MapLayersSheet({
    required this.layers,
    required this.isOn,
    required this.onToggle,
  });

  final List<MapLayerChoice> layers;
  final bool Function(String key) isOn;
  final ValueChanged<String> onToggle;

  @override
  State<_MapLayersSheet> createState() => _MapLayersSheetState();
}

class _MapLayersSheetState extends State<_MapLayersSheet> {
  void _toggle(String key) {
    widget.onToggle(key);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Map'),
          title: t('Map layers'),
          body: t('Choose what this map shows.'),
        ),
        const SizedBox(height: 16),
        for (final (i, layer) in widget.layers.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          MergeSemantics(
            child: ListRow(
              leading: IconPlate(layer.glyph),
              title: layer.label,
              trailing: AppSwitch(
                value: widget.isOn(layer.key),
                onChanged: (_) => _toggle(layer.key),
              ),
              onTap: () => _toggle(layer.key),
            ),
          ),
        ],
      ],
    );
  }
}
