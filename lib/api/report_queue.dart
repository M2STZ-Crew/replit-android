import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_cache.dart';
import 'api_client.dart';
import 'report_job.dart';
import 'session.dart';
import 'session_end.dart';

/// A report that could not reach the server, saved on the phone to send later.
@immutable
class QueuedReport {
  const QueuedReport({
    required this.id,
    required this.lat,
    required this.lng,
    required this.agencies,
    required this.notes,
    required this.queuedAt,
    required this.photoPath,
    this.accuracyM,
    this.byHand = false,
    this.mocked = false,
    this.testing,
    this.confirmedAt,
  });

  final String id;
  final double lat;
  final double lng;
  final double? accuracyM;

  /// Its place was set on the map, not by the phone (v2.0.17).
  final bool byHand;

  /// An app on the phone made its place up (v2.0.18).
  final bool mocked;
  final List<String> agencies;
  final String notes;

  /// When it was written.
  final DateTime queuedAt;
  final String photoPath;

  /// Written with a testing account (`is_practice`, v2.0.16). Null when that
  /// was not known, as for a report from before.
  final bool? testing;

  /// When somebody said that it is still burning ([mayBeOver]).
  final DateTime? confirmedAt;

  /// How long a fire that was written down is taken to be burning.
  static const Duration burning = Duration(minutes: 60);

  /// The fire may be out by now: the phone asks before it sends this
  /// (v2.0.17). A report that had waited for a day rang every station as a
  /// fire that started now.
  bool get mayBeOver =>
      DateTime.now().difference(confirmedAt ?? queuedAt) > burning;

  /// How long it has been waiting. By this phone's own clock, so that a wrong
  /// one does not matter.
  Duration get waited {
    final since = DateTime.now().difference(queuedAt);
    return since.isNegative ? Duration.zero : since;
  }

  QueuedReport confirmed() => _with(confirmedAt: DateTime.now());

  QueuedReport withPhoto(String path) => _with(photoPath: path);

  QueuedReport _with({DateTime? confirmedAt, String? photoPath}) =>
      QueuedReport(
        id: id,
        lat: lat,
        lng: lng,
        accuracyM: accuracyM,
        byHand: byHand,
        mocked: mocked,
        agencies: agencies,
        notes: notes,
        queuedAt: queuedAt,
        photoPath: photoPath ?? this.photoPath,
        testing: testing,
        confirmedAt: confirmedAt ?? this.confirmedAt,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'lat': lat,
    'lng': lng,
    'accuracy_m': accuracyM,
    'by_hand': byHand,
    'mocked': mocked,
    'agencies': agencies,
    'notes': notes,
    'queued_at': queuedAt.toUtc().toIso8601String(),
    'photo_path': photoPath,
    'testing': testing,
    'confirmed_at': confirmedAt?.toUtc().toIso8601String(),
  };

  static QueuedReport fromJson(Map<String, dynamic> j) => QueuedReport(
    id: j['id'] as String,
    lat: (j['lat'] as num).toDouble(),
    lng: (j['lng'] as num).toDouble(),
    accuracyM: (j['accuracy_m'] as num?)?.toDouble(),
    byHand: j['by_hand'] == true,
    mocked: j['mocked'] == true,
    agencies: (j['agencies'] as List).cast<String>(),
    notes: (j['notes'] as String?) ?? '',
    queuedAt: DateTime.parse(j['queued_at'] as String).toLocal(),
    photoPath: j['photo_path'] as String,
    testing: j['testing'] as bool?,
    confirmedAt: DateTime.tryParse('${j['confirmed_at']}')?.toLocal(),
  );
}

/// The offline report queue — "05 Map — offline queue" in the REPLIT-OVERHAUL
/// Figma: "Your report and photo are saved on this phone. They send themselves
/// the second you get signal."
///
/// A report goes in only when the server has not taken a stand on it: it could
/// not be reached, it is down, or this phone has to sign in again first
/// (v2.0.16). One the server *refused* is not queued, because sending it again
/// would be refused again. The photo is written to the app's documents
/// directory and the rest to SharedPreferences, so a queued report survives
/// the app being closed, and is sent then too ([ReportJob], v2.0.17).
///
/// One that waited for more than an hour is not sent before somebody says that
/// it is still burning ([asks], v2.0.17).
///
/// What the server has against the *account* never costs a report: signed in
/// on another phone meanwhile, say, it waits until somebody signs in here.
///
/// A testing account's report stays among the testing accounts, whoever signs
/// in next ([QueuedReport.testing]): a real one drops it, so a test never
/// alerts real people, and a real report waits for a real account.
///
/// `/reports/submit` has no idempotency key, and a retry after a response was
/// lost in transit would file the same report twice — counting one resident as
/// two corroborating reporters. So before each resend the queue asks
/// `/reports/mine` whether a report at exactly these coordinates already
/// landed, and if it did, drops the copy instead of sending it. It has landed
/// when there is a fire of it (v2.0.17): until then it is kept and not sent
/// again, as the server makes the fire by itself.
class ReportQueue {
  ReportQueue._();

  static final ReportQueue instance = ReportQueue._();

  static const Duration retryEvery = Duration(seconds: 15);
  static const String _prefsKey = 'report_queue_v1';

  /// Reports waiting to send, oldest first.
  final ValueNotifier<List<QueuedReport>> pending = ValueNotifier(const []);

  /// True when the last attempt could not reach the server.
  final ValueNotifier<bool> offline = ValueNotifier(false);

  /// Set when the server turned a queued report down, so the UI can say so
  /// instead of the report vanishing without a word.
  final ValueNotifier<String?> lastRejection = ValueNotifier(null);

  /// The report that could go out now, if it is still burning there
  /// ([QueuedReport.mayBeOver]): StillBurning asks, and [confirm] or [discard]
  /// has the answer.
  final ValueNotifier<QueuedReport?> asks = ValueNotifier(null);

  /// A saved report goes out with the app closed as well.
  static bool get sendsItself => ReportJob.works;

  /// Whether trying again by itself may help: there was no answer, or the
  /// server could not take it for now.
  bool get again => _again;
  bool _again = false;

  /// This is the job that runs with the app closed: it tries once.
  bool _closed = false;

  /// Fires once per queued report that reaches the server.
  final StreamController<QueuedReport> _delivered =
      StreamController.broadcast();
  Stream<QueuedReport> get delivered => _delivered.stream;

  // Lazy: nothing is opened until a report is actually queued or retried.
  late ApiClient _api = ApiClient();
  Directory? _dirOverride;
  Timer? _timer;
  Future<void>? _loading;
  Future<int>? _flushing;

  /// Point the queue at a fake server and a temp directory (tests only).
  @visibleForTesting
  void configureForTest({required ApiClient api, required Directory dir}) {
    _api = api;
    _dirOverride = dir;
  }

  @visibleForTesting
  void reset() {
    _timer?.cancel();
    _timer = null;
    _loading = null;
    _flushing = null;
    _again = false;
    _closed = false;
    pending.value = const [];
    offline.value = false;
    lastRejection.value = null;
    asks.value = null;
  }

  Future<Directory> _dir() async {
    final base = _dirOverride ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}report_queue');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Restore anything queued in an earlier session and start retrying it.
  /// Safe to call more than once.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final items = await _stored(prefs);
      if (items.isEmpty) return;
      pending.value = List.unmodifiable(items);
      _schedule();
    } catch (_) {
      // A corrupt entry must not stop the app starting.
    }
  }

  Future<List<QueuedReport>> _stored(SharedPreferences prefs) async {
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return const [];
    final reports = [
      for (final report in jsonDecode(raw) as List)
        await _withItsPhoto(
          QueuedReport.fromJson(report as Map<String, dynamic>),
        ),
    ];
    // A report whose photo is gone cannot be sent — the server requires one —
    // so it is not kept pretending to wait.
    return reports.nonNulls.toList();
  }

  /// An iPhone moves the app's folder with every update, and the address that
  /// was kept leads nowhere then: a report that waited for a signal was thrown
  /// away (v2.0.18). Its photo moved along, under the same name.
  Future<QueuedReport?> _withItsPhoto(QueuedReport report) async {
    if (File(report.photoPath).existsSync()) return report;
    final name = report.photoPath.split(RegExp(r'[/\\]')).last;
    final moved = '${(await _dir()).path}${Platform.pathSeparator}$name';
    return name.isNotEmpty && File(moved).existsSync()
        ? report.withPhoto(moved)
        : null;
  }

  /// Changes the list here and on the phone. The one on the phone is read
  /// again first: the job that runs with the app closed may have sent a report
  /// since, or the app written one.
  Future<void> _change(
    List<QueuedReport> Function(List<QueuedReport> reports) how,
  ) async {
    pending.value = List.unmodifiable(how(pending.value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final reports = how(await _stored(prefs));
    await prefs.setString(
      _prefsKey,
      jsonEncode([for (final r in reports) r.toJson()]),
    );
    pending.value = List.unmodifiable(reports);
  }

  /// Whether the account signed in here is a testing one, or null when that
  /// is not known.
  static bool? get testingAccount {
    final me = ApiCache.instance.peek<Map<String, dynamic>>(ApiCache.me);
    return me == null ? null : me['is_practice'] == true;
  }

  /// Save a report that could not be sent, and start retrying it. [reached]:
  /// the server was, and could not take it for now.
  Future<QueuedReport> enqueue({
    required double lat,
    required double lng,
    double? accuracyM,
    required List<String> agencies,
    required String notes,
    required List<int> photoBytes,
    bool byHand = false,
    bool mocked = false,
    bool? testing,
    bool reached = false,
  }) async {
    await load();
    final now = DateTime.now();
    final id = now.microsecondsSinceEpoch.toString();
    final dir = await _dir();
    final photo = File('${dir.path}${Platform.pathSeparator}$id.jpg');
    await photo.writeAsBytes(photoBytes, flush: true);
    final report = QueuedReport(
      id: id,
      lat: lat,
      lng: lng,
      accuracyM: accuracyM,
      byHand: byHand,
      mocked: mocked,
      agencies: agencies,
      notes: notes,
      queuedAt: now,
      photoPath: photo.path,
      testing: testing,
    );
    offline.value = !reached;
    await _change((reports) => [...reports, report]);
    _schedule();
    return report;
  }

  void _schedule() {
    if (_closed) return;
    final waiting = pending.value;
    unawaited(ReportJob.sync(waiting: waiting.any((r) => !r.mayBeOver)));
    if (waiting.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(retryEvery, (_) => flush());
  }

  /// It is still burning there: [report] goes out, now or once there is a
  /// signal. Asked again only if it waits for another hour.
  Future<int> confirm(QueuedReport report) async {
    if (asks.value?.id == report.id) asks.value = null;
    await _change(
      (reports) => [
        for (final r in reports) r.id == report.id ? r.confirmed() : r,
      ],
    );
    _schedule();
    return flush();
  }

  /// It is not: [report] is never sent.
  Future<void> discard(QueuedReport report) => _remove(report);

  Future<void> _remove(QueuedReport report) async {
    if (asks.value?.id == report.id) asks.value = null;
    await _change(
      (reports) => [
        for (final r in reports)
          if (r.id != report.id) r,
      ],
    );
    try {
      final f = File(report.photoPath);
      if (f.existsSync()) await f.delete();
    } catch (_) {
      // A stray file in the app's own directory is harmless.
    }
    _schedule();
  }

  /// The job with the app closed: one attempt. True when another may help.
  Future<bool> sendWhileClosed() async {
    _closed = true;
    await flush();
    return again;
  }

  /// Try to send everything queued. Returns how many reports got through, in
  /// the attempt that is under way if there is one.
  Future<int> flush() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<int> _flush() async {
    await load();
    _again = false;
    var sent = 0;
    for (final report in List.of(pending.value)) {
      final account = testingAccount;
      if (report.testing == true && account == false) {
        await _remove(report);
        continue;
      }
      // Not known yet, right after signing in: a real report does not wait
      // for that, a test does.
      if (report.testing == true && account == null) continue;
      if (report.testing == false && account == true) continue;
      final outcome = await _deliver(report);
      offline.value = outcome == _Outcome.unreachable;
      switch (outcome) {
        case _Outcome.unreachable:
          _again = true;
          return sent;
        case _Outcome.sent:
          sent++;
          await _remove(report);
          _delivered.add(report);
        case _Outcome.refused:
          await _remove(report);
        case _Outcome.later:
          _again = true;
        // Somebody has to do something first: sign in, or say whether it is
        // still burning.
        case _Outcome.asks:
          asks.value = report;
        case _Outcome.held:
      }
    }
    return sent;
  }

  Future<_Outcome> _deliver(QueuedReport report) async {
    final asked = Session.instance.current;
    try {
      try {
        final landed = await _landed(report);
        if (landed != null) return landed ? _Outcome.sent : _Outcome.later;
      } on ApiException catch (e) {
        // Nothing about the report yet, only about the account.
        if (e.statusCode == 401) await SessionEnd.of(asked);
        return noAnswerFrom(e) ? _Outcome.later : _Outcome.held;
      }
      if (report.mayBeOver) return _Outcome.asks;
      final bytes = await File(report.photoPath).readAsBytes();
      await _api.submitReport(
        lat: report.lat,
        lng: report.lng,
        accuracyM: report.accuracyM,
        agencies: report.agencies,
        notes: report.notes,
        photoBytes: bytes,
        byHand: report.byHand,
        mocked: report.mocked,
        waited: report.waited,
        within: ApiClient.savedReportLimit,
      );
      return _Outcome.sent;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await SessionEnd.of(asked);
        return _Outcome.held;
      }
      if (noAnswerFrom(e)) return _Outcome.later;
      if (hasItsOwnPage(e)) return _Outcome.held;
      if (e.statusCode == 409) {
        final landed = await _landedMeanwhile(report);
        if (landed != null) return landed ? _Outcome.sent : _Outcome.later;
      }
      lastRejection.value = e.message;
      return _Outcome.refused;
    } on FileSystemException {
      // The photo is gone; the server will not take a report without one.
      lastRejection.value = 'A queued report lost its photo and was dropped.';
      return _Outcome.refused;
    } catch (_) {
      return _Outcome.unreachable;
    }
  }

  /// Refused for a report that is open already: it may be this one. The form
  /// gives up on a slow connection, and what it sent can still arrive after
  /// the look before this attempt (v2.0.16).
  Future<bool?> _landedMeanwhile(QueuedReport report) async {
    try {
      return await _landed(report);
    } catch (_) {
      return null;
    }
  }

  /// Whether an earlier attempt reached the server even though its reply
  /// never came back: null if not, false while there is no fire of it yet.
  /// Coordinates are compared exactly: they travel as the same double both
  /// times, so a match is this report and not a neighbour's.
  Future<bool?> _landed(QueuedReport report) async {
    final mine = await _api.getMyReports();
    final since = report.queuedAt.subtract(const Duration(minutes: 2));
    for (final raw in mine.cast<Map<String, dynamic>>()) {
      final lat = (raw['device_lat'] as num?)?.toDouble();
      final lng = (raw['device_lng'] as num?)?.toDouble();
      final created = DateTime.tryParse('${raw['created_at']}');
      if (lat == null || lng == null || created == null) continue;
      if (lat == report.lat && lng == report.lng && created.isAfter(since)) {
        return raw['area_id'] != null;
      }
    }
    return null;
  }
}

enum _Outcome { sent, refused, later, held, asks, unreachable }
