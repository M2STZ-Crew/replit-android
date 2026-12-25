import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../api/api_client.dart';
import '../api/water_near.dart';
import '../i18n/i18n.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'field_ops.dart' show showUsedWaterSheet;
import 'toast.dart';

/// "Used a hydrant?" on scene: whether the source a unit drew from worked,
/// for the CIAR's water record and every map. The server takes it from
/// whoever went to the fire (Responder RES-19; Coordinator COO-15b).
class UsedWaterRow extends StatelessWidget {
  const UsedWaterRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListRow(
    key: const ValueKey('used-a-hydrant'),
    leading: const IconPlate(AppIcons.fireHydrant),
    title: t('Used a hydrant?'),
    subtitle: t('Say if it worked, for the CIAR'),
    chevron: true,
    onTap: onTap,
  );
}

/// The water sources within 1 km of [fire] (of [here] when the fire has no
/// place yet), nearest first, then whether the one picked worked. Completes
/// with true once the answer is saved.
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
  final saved = await showUsedWaterSheet(
    context,
    sources: sources,
    fire: fire,
    describeError: (e) => e is ApiException ? e.message : null,
    onSave: (source, {required worked}) =>
        api.recordUsedWater(incidentId, source, worked: worked),
  );
  return saved != null;
}
