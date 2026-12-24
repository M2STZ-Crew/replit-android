import 'dart:async';

import 'package:flutter/foundation.dart';

import '../i18n/i18n.dart';
import '../models/ciar.dart';
import '../models/field_ops.dart' show CiarState;
import 'api_client.dart';
import 'live_refresh.dart';

/// One fire's CIAR, read again for as long as it can still change: every few
/// seconds while it is written, every minute while it waits for a team or for
/// the server's next try, and at once when something happens at the incident.
///
/// Nobody presses anything for it: there is no "try again" for a CIAR that
/// could not be written, only for a read that did not get through.
class CiarWatch extends ChangeNotifier {
  CiarWatch(this.areaId, {required ApiClient api, this.ciar}) : _api = api;

  static const Duration whileWriting = Duration(seconds: 5);
  static const Duration whileWaiting = Duration(seconds: 60);

  final String areaId;
  final ApiClient _api;

  /// Where it stands, as last read. A later read that fails leaves it.
  Ciar? ciar;

  /// Why there is nothing to show; null once [ciar] has been read.
  String? error;

  late final LiveRefresh _live = LiveRefresh([incidentChannel(areaId)], read);
  Timer? _next;
  int _turn = 0;
  bool _gone = false;

  void start() {
    _live.start();
    read();
  }

  @override
  void dispose() {
    _gone = true;
    _next?.cancel();
    _live.dispose();
    super.dispose();
  }

  Future<void> read() async {
    final turn = ++_turn;
    _next?.cancel();
    Ciar? got;
    String? refused;
    try {
      got = await _api.getCiar(areaId);
    } on ApiException catch (e) {
      if (e.statusCode == 404) got = await _withoutCiar();
      refused = e.message;
    } catch (_) {
      refused = t('Check your connection and try again.');
    }
    if (_gone || turn != _turn) return;
    ciar = got ?? ciar;
    error = ciar == null ? refused : null;
    final now = ciar;
    if (now == null || !now.settled) {
      final writing = now == null || now.state == CiarState.generating;
      _next = Timer(writing ? whileWriting : whileWaiting, read);
    }
    notifyListeners();
  }

  /// A server from before v1.12.57 writes no CIAR: its last report closes the
  /// incident.
  Future<Ciar?> _withoutCiar() async {
    try {
      final incident = await _api.getIncident(areaId);
      return Ciar(
        state: CiarState.failed,
        noAiKey: true,
        status: '${incident['status']}',
      );
    } catch (_) {
      return null;
    }
  }
}
