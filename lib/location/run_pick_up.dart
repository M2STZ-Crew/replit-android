import '../api/api_client.dart';
import '../models/area_view.dart';
import 'responder_tracker.dart';

/// Finds the fire this person is going to when no page of theirs has it open:
/// they went from another screen, or the app was closed on the way. Sharing
/// starts again without waiting for them to open it ("5 s while dispatched",
/// §6).
///
/// Coordinators too since v2.0.17: a coordinator who said "I am going" shared
/// nothing after a restart until they opened LIVE.
class RunPickUp {
  RunPickUp({
    required this.api,
    required this.tracker,
    required this.myId,
    required this.orgId,
  });

  final ApiClient api;
  final ResponderTracker tracker;
  final String myId;
  final String? orgId;

  bool _checking = false;

  /// Reads who is going to the [areas] on the ground — usually none, rarely
  /// two. The ids of those this person is going to; null when it could not
  /// ask, or need not. A run makes its fire this station's, wherever it is.
  Future<Set<String>?> look(Iterable<AreaView> areas) async {
    if (tracker.isSharing || _checking) return null;
    _checking = true;
    try {
      for (final a in areas) {
        if (!a.live || a.elsewhere || !_maybeMine(a)) continue;
        final dispatches = (await api.getDispatches(
          a.id,
        )).cast<Map<String, dynamic>>();
        final mine = dispatches
            .where((d) => d['responder_id'] == myId && d['status'] == 'active')
            .firstOrNull;
        if (mine == null) continue;
        await tracker.start(incidentId: a.id, dispatchId: mine['id'] as String);
        return {a.id};
      }
      return const {};
    } catch (_) {
      // Tried again on the next read.
      return null;
    } finally {
      _checking = false;
    }
  }

  /// Somebody of this person's organization is going there, or the server does
  /// not say (before 1.12.70).
  bool _maybeMine(AreaView a) {
    final going = a.raw['going_organization_ids'];
    return orgId == null || going is! List || going.contains(orgId);
  }
}
