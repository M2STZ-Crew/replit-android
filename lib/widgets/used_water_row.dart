import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../api/api_client.dart';
import '../api/water_near.dart';
import '../i18n/i18n.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'field_ops.dart' show showWaterReadingSheet;
import 'toast.dart';

/// "Used a hydrant?" on scene: how much water is left in the source a unit
/// drew from, for the CIAR's water record. The server takes it from whoever
/// went to the fire (Responder RES-19; Coordinator COO-15b "Update water
/// levels").
class UsedWaterRow extends StatelessWidget {
  const UsedWaterRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListRow(
    key: const ValueKey('used-a-hydrant'),
    leading: const IconPlate(AppIcons.fireHydrant),
    title: t('Used a hydrant?'),
    subtitle: t('Update how much water is left — it goes into the CIAR'),
    chevron: true,
    onTap: onTap,
  );
}

/// The water sources within 1 km of [fire] (of [here] when the fire has no
/// place yet), nearest first, then how much is left in the one picked.
/// Completes with true once the level is saved.
Future<bool> recordUsedWater(
  BuildContext context, {
  required ApiClient api,
  required String incidentId,
  required LatLng? fire,
  LatLng? here,
}) async {
  final sources = await waterSourcesNear(api, fire ?? here);
  if (!context.mounted) return false;
  if (sources == null) {
    ScaffoldMessenger.of(context).toast(
      t('Could not load the water sources. Check your signal.'),
      ToastTone.error,
    );
    return false;
  }
  final saved = await showWaterReadingSheet(
    context,
    sources: sources,
    fire: fire,
    describeError: (e) => e is ApiException ? e.message : null,
    onSave: (source, pct, note) async {
      await api.recordWaterLevel(
        incidentId,
        sourceType: source.kind.readingType,
        sourceId: source.id,
        levelPct: pct,
        note: note,
      );
    },
  );
  return saved != null;
}
