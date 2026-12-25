import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'barangay_layer.dart';

/// What a map says of what it draws (v2.0.4).
enum MapNote {
  /// The layers' places wait for a closer look (map_layer_gate.dart).
  zoomIn,

  /// A fire risk in view is only an estimate (barangay_layer.dart).
  riskEstimate,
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
                  MapNote.riskEstimate => MapNotePill(
                    key: const ValueKey('risk-estimate-note'),
                    highRiskLabel(estimate: true),
                    mark: const EstimateMark(),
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
    t('Zoom in to see the places you turned on'),
  );
}

/// One note, small over the map.
class MapNotePill extends StatelessWidget {
  const MapNotePill(this.text, {super.key, this.mark});

  final String text;

  /// What it speaks of, as the map draws it.
  final Widget? mark;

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mark != null) ...[mark!, const SizedBox(width: 8)],
          Flexible(
            child: Text(
              text,
              style: context.type.caption.copyWith(color: pal.onBackground),
            ),
          ),
        ],
      ),
    );
  }
}
