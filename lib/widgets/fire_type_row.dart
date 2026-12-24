import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../location/place_names.dart';
import '../models/area_view.dart';
import '../models/field_ops.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'field_ops.dart';
import 'staff_shell.dart' show StaffAccount;
import 'toast.dart';

/// "What's burning?" on a live incident (PRD v14 §4.5.3; Figma C11 / R09,
/// C18 / R08b): once a fire team is on scene it is asked, and it stays asked
/// — a red row at the top of the sheet — until a fire team answers; then the
/// row names the fire type and the team that said, and a tap by that team
/// corrects it (12 November 2026: the first fire team answers, the next
/// ones do not). Everyone else reads it.
class FireTypeRow extends StatelessWidget {
  const FireTypeRow({super.key, required this.area, this.onPick});

  final AreaView area;

  /// Opens the picker; null where this person may not set it.
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fire = area.fireType;
    if (fire == null) {
      return ListRow(
        key: const ValueKey('fire-type-ask'),
        leading: IconPlate(AppIcons.localFireDepartment, tint: pal.live),
        title: t('What’s burning?'),
        subtitle: onPick == null
            ? t('Waiting for the first team on scene')
            : t('Required on scene. Pick the fire type.'),
        chevron: onPick != null,
        onTap: onPick,
      );
    }
    return ListRow(
      key: const ValueKey('fire-type-set'),
      leading: IconPlate(
        kFireTypeGlyphs[fire.type] ?? AppIcons.localFireDepartment,
      ),
      title: fire.label,
      subtitle: fireTypeSetLine(area),
      chevron: onPick != null,
      onTap: onPick,
    );
  }
}

/// Who said what is burning: "you", or the person by name, then their team.
/// Empty when it is not on record.
String fireTypeSetter(AreaView area) {
  final name = (area.raw['fire_type_set_by_name'] as String?)?.trim();
  final team = area.fireTypeOrgName?.trim();
  final me = (StaffAccount.current?['full_name'] as String?)?.trim();
  return name != null && name.isNotEmpty && name == me
      ? t('you')
      : [
          if (name != null && name.isNotEmpty) name,
          if (team != null && team.isNotEmpty) team,
        ].join(', ');
}

/// Who said it, and when (Figma RES-09): "Fire type set by you · 9:49 PM".
String fireTypeSetLine(AreaView area) {
  final who = fireTypeSetter(area);
  final at = area.at('fire_type_set_at');
  return [
    who.isEmpty
        ? t('Fire type set')
        : t('Fire type set by {who}', {'who': who}),
    if (at != null) clockText(at),
  ].join(' · ');
}

/// What is burning, for a resident (v1.12.49, 18 Nov 2026: "if the fire type
/// is chosen, make other users aware too ... make all of the user aware in the
/// details of the incident"): the fire type the first fire team on scene gave,
/// and which team, never the person. Nothing until a team has said.
class ResidentFireTypeRow extends StatelessWidget {
  const ResidentFireTypeRow({super.key, required this.area});

  /// The incident as GET /areas/{id} gives it.
  final Map<String, dynamic>? area;

  @override
  Widget build(BuildContext context) {
    final raw = area;
    final fire = raw == null ? null : FireClassification.fromIncident(raw);
    if (fire == null) return const SizedBox.shrink();
    final team = (raw!['fire_type_org_name'] as String?)?.trim();
    return ListRow(
      key: const ValueKey('resident-fire-type'),
      leading: const IconPlate(AppIcons.localFireDepartment),
      title: t('Fire type'),
      subtitle: team == null || team.isEmpty
          ? fire.label
          : '${fire.label} · $team',
    );
  }
}

/// Asks "What's burning?" and saves the answer. True when it was saved;
/// false when the sheet was put away, or saving failed (said in a snack bar).
Future<bool> askFireType(
  BuildContext context, {
  required ApiClient api,
  required AreaView area,
}) async {
  final arrived = area.at('arrived_at');
  // Figma RES-08b: "Near F. Victor Street — arrived 9:49 PM · required".
  var label = area.name;
  final c = area.centre;
  if (c != null) {
    try {
      final street = (await PlaceNames.of(c.latitude, c.longitude)).street;
      if (street != null) label = t('Near {street}', {'street': street});
    } catch (_) {
      // No street: the Area's name will do.
    }
  }
  if (!context.mounted) return false;
  final picked = await showFireTypeSheet(
    context,
    areaLabel: label,
    arrivedAt: arrived == null ? null : clockText(arrived),
  );
  if (picked == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await api.setFireType(area.id, picked);
    messenger.toast(
      t('Fire type set: {label}.', {'label': picked.label}),
      ToastTone.success,
    );
    return true;
  } on ApiException catch (e) {
    messenger.toast(e.message, ToastTone.error);
  } catch (_) {
    messenger.toast(
      t('Could not save the fire type. Check your connection.'),
      ToastTone.error,
    );
  }
  return false;
}
