import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'barangay_layer.dart';

/// What a map says of what it draws (v2.0.4).
enum MapNote {
  /// The layers' places wait for a closer look (map_layer_gate.dart).
  zoomIn,

  /// What the fire risk's colours mean (barangay_layer.dart).
  fireRisk,
}

/// The notes a map's layers have up. A layer says so as it draws; the screen
/// shows them with [MapNotesView] under its card, clear of the chips, the
/// buttons and whatever else it puts over the map.
class MapNotes extends ValueNotifier<Set<MapNote>> {
  MapNotes() : super(const {});

  bool _disposed = false;

  /// For a layer's build: it takes effect once the frame is done.
  void show(MapNote note, {required bool when}) {
    if (value.contains(note) == when) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      value = {
        for (final n in MapNote.values)
          if (n == note ? when : value.contains(n)) n,
      };
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The notes that are up, one under another; none takes any room or touch.
class MapNotesView extends StatelessWidget {
  const MapNotesView(this.notes, {super.key});

  final MapNotes notes;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: notes,
    builder: (context, up, _) => IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final note in MapNote.values)
            if (up.contains(note))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: switch (note) {
                  MapNote.zoomIn => const ZoomInHint(),
                  MapNote.fireRisk => const RiskLegend(
                    key: ValueKey('risk-legend'),
                  ),
                },
              ),
        ],
      ),
    ),
  );
}

/// "Zoom in to see the places you turned on".
class ZoomInHint extends StatelessWidget {
  const ZoomInHint({super.key});

  @override
  Widget build(BuildContext context) => MapNotePill(
    key: const ValueKey('zoom-in-hint'),
    child: Text(
      t('Zoom in to see the places you turned on'),
      style: context.type.caption.copyWith(color: context.pal.onBackground),
    ),
  );
}

/// One note, small over the map.
class MapNotePill extends StatelessWidget {
  const MapNotePill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: pal.surfaceSolid.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.line),
      ),
      child: child,
    );
  }
}
