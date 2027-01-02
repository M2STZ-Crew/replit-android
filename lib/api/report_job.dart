import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'report_queue.dart';
import 'session.dart';

/// Sends a report that waits on the phone with RepLiT closed (v2.0.17).
///
/// "It sends itself when the signal is back" was only true with the app open:
/// a timer inside it tried again, and Android stops that soon after somebody
/// leaves the app. A report written where there was no signal stayed in the
/// pocket. So while one waits ([sync]), Android's WorkManager has the job of
/// sending it as soon as the phone is connected, whatever became of the app.
///
/// Android only. An iPhone gives no such promise, and says to keep the app
/// open instead ([ReportQueue.sendsItself]).
abstract final class ReportJob {
  static const String task = 'replit-saved-report';

  /// Under which the open app is found by the job, which runs beside it.
  static const String _name = 'replit-saved-report';

  static bool get works =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// For tests: stands in for WorkManager.
  @visibleForTesting
  static ReportJobScheduler? schedulerOverride;

  static ReportJobScheduler get scheduler =>
      schedulerOverride ?? const _WorkManagerJob();

  /// There is a report to send, or none any more.
  static Future<void> sync({required bool waiting}) async {
    if (!works) return;
    try {
      await (waiting ? scheduler.schedule(task) : scheduler.cancel(task));
    } catch (_) {
      // No WorkManager: the open app still sends it.
    }
  }

  static ReceivePort? _open;

  /// The open app does the job itself when it is asked to: two of them would
  /// send the report twice. Called once in main().
  static void listen() {
    if (!works || _open != null) return;
    final port = _open = ReceivePort();
    // One of a start before, which is gone.
    IsolateNameServer.removePortNameMapping(_name);
    IsolateNameServer.registerPortWithName(port.sendPort, _name);
    port.listen((job) async {
      if (job is! SendPort) return;
      job.send(true);
      await ReportQueue.instance.flush();
      job.send(ReportQueue.instance.again);
    });
  }

  @visibleForTesting
  static void stopListening() {
    _open?.close();
    _open = null;
    IsolateNameServer.removePortNameMapping(_name);
  }

  /// The job. False: Android tries again, a little later each time.
  static Future<bool> run({
    Duration patience = const Duration(seconds: 3),
  }) async => !(await _openApp(patience) ?? await _closedApp());

  /// Lets the open app do it: whether it has to be tried again. Null when
  /// there is none, or it is asleep.
  static Future<bool?> _openApp(Duration patience) async {
    final app = IsolateNameServer.lookupPortByName(_name);
    if (app == null) return null;
    final port = ReceivePort();
    final answers = StreamIterator<dynamic>(port);
    try {
      app.send(port.sendPort);
      if (!await answers.moveNext().timeout(patience, onTimeout: () => false)) {
        return null;
      }
      // Android stops a job after ten minutes.
      final done = await answers.moveNext().timeout(
        const Duration(minutes: 8),
        onTimeout: () => false,
      );
      return !done || answers.current == true;
    } finally {
      port.close();
    }
  }

  static Future<bool> _closedApp() async {
    await Session.instance.restore();
    // It waits for somebody to sign in, and the sign-in page says so.
    if (!Session.instance.isAuthenticated) return false;
    return ReportQueue.instance.sendWhileClosed();
  }
}

/// What starts a job that waits for internet: WorkManager on a phone.
abstract class ReportJobScheduler {
  const ReportJobScheduler();
  Future<void> schedule(String name);
  Future<void> cancel(String name);
}

class _WorkManagerJob extends ReportJobScheduler {
  const _WorkManagerJob();

  @override
  Future<void> schedule(String name) => Workmanager().registerOneOffTask(
    name,
    name,
    constraints: Constraints(networkType: NetworkType.connected),
    // Not from the beginning again on every start of the app.
    existingWorkPolicy: ExistingWorkPolicy.keep,
    // After half a minute, then a minute, and so on.
    backoffPolicy: BackoffPolicy.linear,
    backoffPolicyDelay: const Duration(seconds: 30),
  );

  @override
  Future<void> cancel(String name) => Workmanager().cancelByUniqueName(name);
}
