import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_version.dart';
import '../phone_question.dart';
import '../store_build.dart';
import '../i18n/i18n.dart';
import '../location/location_ask.dart';
import '../location/location_beacon.dart';
import '../alerts/alert_sound.dart';
import '../alerts/app_start.dart';
import '../alerts/fire_on_screen.dart';
import '../alerts/inbox_watcher.dart';
import '../alerts/phone_alerts.dart';
import '../alerts/ringer.dart';
import '../models/active_report.dart';
import '../widgets/app_icons.dart';
import '../widgets/toast.dart';
import 'api_cache.dart';
import 'alerts_end.dart';
import 'api_client.dart';
import 'notification_router.dart';
import 'report_queue.dart';
import 'session.dart';

/// Background FCM handler — must be a top-level, entry-point function.
///
/// Notification-payload messages are shown by Android automatically while the
/// app is backgrounded/terminated — in the channel the server names, so a fire
/// rings with the fire alarm — so there's nothing to do here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

/// Owns the device's FCM lifecycle: registers the token with the backend
/// (POST /devices), pushes the user's location for 100 m neighborhood alerts,
/// surfaces foreground pushes in-app, and unregisters on logout.
///
/// v1.12.6: every push opens what it is about when tapped — in the shade, or
/// on the banner shown while the app is open ([NotificationRouter]).
///
/// v1.12.9: a push arriving while the app is open plays the recording it
/// names (`sound_category`), as its notification channel does while the app
/// is closed; a silent reminder only vibrates.
///
/// v2.0.12: only if that is its own recording ([AlertSound]), and after the
/// one that is playing, its words with it ([Ringer]).
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Lets foreground pushes show a SnackBar without a BuildContext.
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// Lets a tapped notification navigate / show a dialog without a BuildContext.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String _kEnabledKey = 'push_enabled';

  /// The longest the GPS may take for one report of where the phone is.
  static const Duration _positionWait = Duration(minutes: 1);

  ApiClient _api = ApiClient();
  String? _token;

  /// Google's address for this phone's alerts. Replaceable in tests.
  @visibleForTesting
  Future<String?> Function() askToken = _googles;
  static Future<String?> _googles() => FirebaseMessaging.instance.getToken();

  /// As if RepLiT had just been installed, talking to [api]; for tests.
  @visibleForTesting
  void configureForTest({ApiClient? api, Future<String?> Function()? token}) {
    _api = api ?? ApiClient();
    askToken = token ?? _googles;
    _token = null;
    _registered = false;
    _toldShown = null;
    _triedAt = null;
    _noToken = 0;
  }

  /// As if half a minute had gone by since the last try; for tests.
  @visibleForTesting
  void forgetTryForTest() => _triedAt = null;

  /// Sent with the device, so the server knows which build each phone runs.
  /// A Google Play copy adds " play" (v1.12.44): Play updates it, so the
  /// server never tells it of a GitHub release.
  static String? get _version => StoreBuild.deviceVersion(AppVersion.label);
  bool _listenersReady = false;

  /// The alert opened last. Firebase tells twice of a tap that starts the app:
  /// as the message it began with, and as one that was opened. Its page then
  /// lay there twice (v2.0.12).
  String? _openedLast;

  /// Whether the user has emergency alerts switched on (default true).
  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kEnabledKey) ?? true;
  }

  /// Toggle alerts: registers (+ pushes location) or unregisters this device.
  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, enabled);
    if (enabled) {
      await syncForUser();
    } else {
      await unregister();
    }
  }

  /// The same as switching them on, for who does not wait for the phone to be
  /// registered and located, which can take a minute (v2.0.17).
  Future<void> turnOn() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, true);
    unawaited(syncForUser());
  }

  /// One-time listener setup — call once in main() after Firebase.initializeApp.
  void initListeners() {
    if (_listenersReady) return;
    _listenersReady = true;
    FirebaseMessaging.onMessage.listen(onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(onOpened);
    FirebaseMessaging.instance.onTokenRefresh.listen(_onTokenRefresh);
    // App launched from a terminated state by tapping a notification.
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) onOpened(message);
    });
  }

  /// After auth: request permission, register the token, and push location so
  /// this device can receive nearby-incident alerts. Best-effort and silent.
  Future<void> syncForUser() async {
    if (!Session.instance.isAuthenticated) return;
    if (!await isEnabled()) return;
    try {
      await PhoneQuestion.ask(PhoneAlerts.question);
      if (!await _register(shown: await PhoneAlerts.shown())) return;
      await _pushLocation();
    } catch (_) {
      // FCM unconfigured / offline — push simply stays inactive.
    }
    // A language chosen on this phone that the account does not have yet
    // (signed out, or offline) goes to the account; otherwise the app
    // follows the account's (LanguageChoice.adopt).
    if (LanguageChoice.unsaved) {
      try {
        await _api.setLanguage(LanguageChoice.current.value.code);
        await LanguageChoice.markUnsaved(false);
      } catch (_) {
        // Sent again on the next sign-in.
      }
    }
    // Reports while the app is closed, where location is allowed for it.
    await LocationBeacon.syncClosed(alertsOn: true);
  }

  /// Whether the server knows this phone, and what it was told of its alerts
  /// (`alerts_on`).
  bool _registered = false;
  bool? _toldShown;
  DateTime? _triedAt;
  bool _registering = false;

  /// How often Google gave this phone no address for alerts, with the internet
  /// there.
  int _noToken = 0;

  /// Nothing sent to this phone arrives: an iPhone's copy of RepLiT, or an
  /// Android without Google Play services (v2.0.17).
  bool get unreachable => InboxWatcher.needed || _noToken >= 2;

  /// A registration that failed is tried again after this long.
  static const Duration _again = Duration(seconds: 30);

  /// Registers this phone once more if that failed the last time, or if it
  /// shows alerts now and did not before, or the other way round (v2.0.17).
  /// Signed in with a weak signal, it stayed unknown to the server until
  /// RepLiT was started again. Asked with every look ([PhoneAlerts.look]).
  Future<void> keepRegistered({required bool? shown}) async {
    if (!Session.instance.isAuthenticated || _registering) return;
    if (_registered &&
        (shown == null || shown == _toldShown) &&
        !await _moved()) {
      return;
    }
    final tried = _triedAt;
    if (tried != null && DateTime.now().difference(tried) < _again) return;
    if (!await isEnabled()) return;
    await _register(shown: shown);
  }

  /// Whether this phone's alerts go elsewhere than the server was told: its
  /// address may have been given up ([AlertsEnd]) just when somebody signed in
  /// (v2.0.18).
  Future<bool> _moved() async {
    final now = await _safeToken();
    return now != null && now != _token;
  }

  /// Tells the server of this phone: where its alerts go, and whether it shows
  /// them. False when it could not.
  Future<bool> _register({required bool? shown}) async {
    if (_registering) return false;
    _registering = true;
    _triedAt = DateTime.now();
    try {
      await AlertsEnd.cancel();
      final token = await _address();
      if (token == null) return false;
      _token = token;
      await _api.registerDevice(
        fcmToken: token,
        deviceName: 'RepLiT Android',
        appVersion: _version,
        alertsOn: shown,
      );
      _registered = true;
      _toldShown = shown;
      return true;
    } catch (_) {
      _registered = false;
      return false;
    } finally {
      _registering = false;
    }
  }

  /// Where Google delivers this phone's alerts. Without one, they ring from
  /// the inbox while RepLiT is open ([InboxWatcher]).
  Future<String?> _address() async {
    String? token;
    try {
      token = await askToken();
    } on FirebaseException catch (e) {
      // Not set up at all (tests): that says nothing about the phone.
      if (e.plugin != 'firebase_messaging') return null;
      if ('${e.message}'.contains('MISSING_INSTANCEID_SERVICE')) _noToken++;
    }
    if (token != null) {
      _noToken = 0;
      if (!InboxWatcher.needed) InboxWatcher.instance.stop();
      return token;
    }
    if (!ReportQueue.instance.offline.value) _noToken++;
    if (unreachable) InboxWatcher.instance.start(force: true);
    return null;
  }

  /// Re-send the current GPS so this user stays locatable for nearby-incident
  /// alerts: on app resume, and every few minutes while the app is open
  /// ([LocationBeacon.startOpen]). The server counts a location only while it
  /// is fresh. [ask] false never prompts for permission — the timer must not.
  /// Best-effort and silent.
  Future<void> refreshLocation({bool ask = true}) async {
    if (!Session.instance.isAuthenticated) return;
    if (!await isEnabled()) return;
    await _pushLocation(ask: ask);
  }

  Future<void> _pushLocation({bool ask = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) {
        perm = await LocationAsk.request(byItself: true);
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      // Not for ever: what follows the sign-in's report waits for it.
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: _positionWait),
      );
      await _api.updateMyLocation(pos.latitude, pos.longitude);
      await LocationBeacon.markSent();
    } catch (_) {
      // ignore
    }
  }

  Future<void> _onTokenRefresh(String token) async {
    _token = token;
    // Refused or late, it is registered with the next look.
    _registered = false;
    if (!Session.instance.isAuthenticated || !await isEnabled()) return;
    await _register(shown: await PhoneAlerts.shown());
  }

  /// What says that a fire has begun, or goes on.
  static const _burning = {
    'incident_new',
    'incident_reminder',
    'neighborhood_alert',
    'fire_alert',
    'fire_verified',
  };

  /// A phone that slept without a signal gets its alerts when it wakes. One
  /// this old is asked about first, for this long (v2.0.18): a station heard a
  /// new fire that had been rejected a minute and a half before.
  static const Duration late = Duration(seconds: 45);
  static const Duration _lateWait = Duration(seconds: 4);

  static bool _isLate(RemoteMessage message) {
    final sent = message.sentTime;
    return sent != null &&
        DateTime.now().difference(sent) > late &&
        _burning.contains(message.data['type']) &&
        message.data['area_id'] is String;
  }

  Future<bool> _isOver(String areaId) async {
    try {
      final area = await _api.getArea(areaId).timeout(_lateWait);
      return const {
        'rejected',
        'declined',
        'merged',
        'fire_out',
        'post_incident_report',
        'closed',
      }.contains(area['status']);
    } catch (_) {
      // Not known: rung once too often rather than not at all.
      return false;
    }
  }

  /// The question about a fire near them that waits until their own report is
  /// written. The newest: the others are in Alerts.
  RemoteMessage? _question;

  /// "Do you see it too?" opened over the camera, in front of a fire
  /// (v2.0.18).
  Future<void> _askAfterReport(RemoteMessage message) async {
    final first = _question == null;
    _question = message;
    if (!first) return;
    await ReportComposer.over;
    final question = _question;
    _question = null;
    if (question == null) return;
    // They have just said that they see it.
    if (ActiveReportStore.mine?.areaId == question.data['area_id']) return;
    onOpened(question);
  }

  /// A push that came while the app is open. Public for tests.
  @visibleForTesting
  void onForeground(RemoteMessage message) {
    if (!_isLate(message)) return _take(message);
    unawaited(
      _isOver(message.data['area_id'] as String).then((over) {
        if (!over) _take(message);
      }),
    );
  }

  void _take(RemoteMessage message) {
    final type = message.data['type'] as String?;
    // The account's own news: Profile, showing it, asks again (v1.12.42).
    if (type == 'national_id_reviewed') ApiCache.instance.accountChangedNow();
    // Every alert vibrates, silent reminders included (v1.12.35).
    final sound = AlertSound.ofPush(message.data);
    // A fire near them, with the app open: straight to "Do you see it too?"
    // ("11 Corroborate", 100 m) — or, for staff, the incident.
    if (type == 'neighborhood_alert') {
      unawaited(Ringer.instance.ring(sound));
      if (ReportComposer.active) {
        unawaited(_askAfterReport(message));
      } else if (!ShowsFire.isAsked(message.data['area_id'] as String?)) {
        onOpened(message);
      }
      return;
    }
    final notification = message.notification;
    final title = notification?.title ?? 'RepLiT';
    final body = notification?.body ?? (message.data['body'] as String?) ?? '';
    unawaited(
      Ringer.instance.ring(
        sound,
        onTurn: () => tell(
          type: type,
          data: message.data,
          title: title,
          body: body,
          onOpen: canOpen(type, message.data) ? () => onOpened(message) : null,
        ),
      ),
    );
  }

  /// Says news that came while the app is open: on the fire's own page when
  /// that is in front ([ShowsFire], v2.0.6), else over whatever is.
  static void tell({
    required String? type,
    required Map<String, dynamic> data,
    required String title,
    required String body,
    VoidCallback? onOpen,
  }) {
    if (body.isEmpty) return;
    final urgent = fireAlertTypes.contains(type);
    final about = switch (data['area_id']) {
      final String id when fireNewsTypes.contains(type) => id,
      _ => null,
    };
    final page = ShowsFire.inFront(about);
    if (page != null &&
        page.onFireNews((
          title: title,
          body: body,
          urgent: urgent,
          type: type,
        ))) {
      return;
    }
    messengerKey.currentState?.alert(
      inAppBanner(
        title: title,
        body: body,
        fire: urgent,
        // It would lead to where they already are.
        onOpen: page == null ? onOpen : null,
        duration: type == 'test' ? testBannerFor : bannerFor,
      ),
      about: about,
    );
  }

  /// How long the in-app banner for a push stays up without a tap.
  static const Duration bannerFor = Duration(seconds: 10);

  /// A test alert is a check, not news, and has nothing to open.
  static const Duration testBannerFor = Duration(seconds: 4);

  /// The banner a push shows while the app is open ("Help is on the way",
  /// Open): the app's toast, on a red tint for a fire. It goes away by itself
  /// after [bannerFor] whether or not Open was tapped. The Alerts list keeps
  /// every one.
  static SnackBar inAppBanner({
    required String title,
    required String body,
    required bool fire,
    VoidCallback? onOpen,
    Duration duration = bannerFor,
  }) {
    return toastBar(
      ToastBody(
        title,
        detail: body,
        tone: fire ? ToastTone.error : ToastTone.info,
        glyph: fire ? AppIcons.localFireDepartment : AppIcons.notifications,
        tinted: fire,
        action: onOpen == null ? null : t('Open'),
        onAction: onOpen,
      ),
      duration: duration,
    );
  }

  /// A push was tapped — in the shade, or OPEN on the in-app banner. Opens
  /// what it is about for whoever is signed in ([NotificationRouter]): the
  /// incident for staff, "Do you see it too?" for a neighbour, the live
  /// tracker for the resident who reported it, the alarm queue for BFP. While
  /// the app starts, once home is up ([AppStart]). Public for tests.
  @visibleForTesting
  void onOpened(RemoteMessage message) {
    final id = message.messageId;
    if (id != null && id == _openedLast) return;
    _openedLast = id;
    unawaited(
      AppStart.home.then((me) async {
        final nav = navigatorKey.currentState;
        if (nav == null) return;
        await NotificationRouter(api: _api).open(
          nav,
          type: message.data['type'] as String?,
          data: message.data,
          me: me,
        );
      }),
    );
  }

  /// How long the server has to take this phone off.
  static const Duration _tellIn = Duration(seconds: 4);

  /// On logout, and with the alerts switched off: takes this phone off the
  /// account, while somebody is still signed in. Without an answer the phone
  /// sees to it by itself ([AlertsEnd], v2.0.18).
  Future<void> unregister() async {
    // No alerts wanted (or signing out): nothing to report while closed. The
    // server is told beside that, whatever Android answers.
    unawaited(LocationBeacon.cancelClosed());
    final token = _token ?? await _safeToken();
    _token = null;
    _registered = false;
    _toldShown = null;
    if (token == null) return;
    final told = await _api
        .unregisterDevice(token)
        .timeout(_tellIn, onTimeout: () => false);
    if (!told) await AlertsEnd.soon();
  }

  Future<String?> _safeToken() async {
    try {
      return await askToken();
    } catch (_) {
      return null;
    }
  }
}
