
package com.m2stz.replit

import android.Manifest
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.security.MessageDigest

class MainActivity : FlutterActivity() {

    /** "updates" when the "downloaded" notification started RepLiT, until
     *  Dart asks for it (takeOpen). */
    private var pendingOpen: String? = null
    private var updatesChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Android closed RepLiT meanwhile, or it is opened from the recent
        // apps: with the intent that once started it.
        val again = savedInstanceState != null ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        AlertTap.read(this, intent, again)
        if (!again) pendingOpen = intent.getStringExtra(UpdateDownloads.EXTRA_OPEN)
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+ would slide the app's first frame up under its
            // fading launch screen. That frame is the app's splash, with the
            // same mark in the same place on the same ground
            // (lib/screens/splash_screen.dart), so the launch screen just goes.
            splashScreen.setOnExitAnimationListener { view -> view.remove() }
        }
        AlertChannels.create(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // lib/security/developer_mode.dart: whether Developer options and USB
        // debugging are on, and Exit on the warning.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "replit/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceSettings" -> result.success(
                        mapOf(
                            "developerOptions" to developerOptionsOn(),
                            "usbDebugging" to usbDebuggingOn()
                        )
                    )
                    "exit" -> {
                        result.success(null)
                        finishAndRemoveTask()
                    }
                    // lib/theme_choice.dart: the app's ground is its own switch,
                    // but Android draws the launch screen before the app runs,
                    // in the phone's light or dark. From Android 13 it keeps a
                    // launch screen theme for the app, used from the next
                    // launch on, so the launch screen has the app's ground and
                    // the hand-off to the splash doesn't flash.
                    "launchGround" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val light = call.argument<Boolean>("light") == true
                            splashScreen.setSplashScreenTheme(
                                if (light) R.style.SplashOnLight else R.style.SplashOnDark
                            )
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    // lib/widgets/email_link_sheet.dart: Open Gmail, once
                    // the link that confirms a resident's email has gone out.
                    "openMailApp" -> result.success(
                        openMailApp(gmailFirst = call.argument<Boolean>("gmail") == true)
                    )
                    // lib/alerts/buzz.dart: every alert vibrates with the
                    // app open too, in the alert channels' rhythm (v1.12.35).
                    "vibrate" -> result.success(
                        vibrate(call.argument<List<Number>>("pattern"))
                    )
                    // lib/alerts/touch.dart: what a touch feels like, and the
                    // SOS button while it is held (v2.0.9).
                    "touch" -> result.success(touch(call.argument<String>("name")))
                    "hum" -> result.success(
                        hum(call.argument<Number>("ms")?.toLong() ?: 2000L)
                    )
                    "hush" -> {
                        vibrator()?.cancel()
                        result.success(true)
                    }
                    // lib/location/location_ask.dart: the exact location, where
                    // only the approximate one is allowed (v2.0.17).
                    "exactLocation" -> askForExactLocation(result)
                    // lib/alerts/phone_alerts.dart: whether an alert would
                    // show here and be heard, and the page of Settings that
                    // changes it (v2.0.17).
                    "alerts" -> result.success(alerts(call.argument<String>("channel")))
                    "alertSettings" -> result.success(
                        openAlertSettings(
                            call.argument<String>("what"),
                            call.argument<String>("channel")
                        )
                    )
                    else -> result.notImplemented()
                }
            }
        // lib/updates/app_updates.dart: "Check for updates". Android's
        // DownloadManager downloads the newest APK from the repository's GitHub
        // releases into files/updates, in the background (UpdateDownloads,
        // v1.12.48); this checks it against the release's SHA-256 and hands it
        // to Android's installer.
        updatesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "replit/updates")
        updatesChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "updatesDir" -> result.success(updatesDir().absolutePath)
                "install" -> installUpdate(
                    call.argument<String>("path"),
                    call.argument<String>("sha256"),
                    result
                )
                "startDownload" -> try {
                    result.success(
                        UpdateDownloads.start(
                            this,
                            call.argument<String>("url") ?: "",
                            call.argument<String>("file") ?: "",
                            call.argument<String>("title") ?: "RepLiT",
                            call.argument<String>("description") ?: "",
                            call.argument<String>("readyTitle") ?: "RepLiT",
                            call.argument<String>("readyText") ?: "",
                            call.argument<String>("channel") ?: "app_update_en_v1"
                        )
                    )
                } catch (e: Exception) {
                    // No DownloadManager (turned off), no external storage:
                    // Dart downloads it itself, as before.
                    result.error("UNAVAILABLE", e.message, null)
                }
                "downloadStatus" -> result.success(
                    UpdateDownloads.status(this, call.argument<Number>("id")?.toLong() ?: -1L)
                )
                "pendingDownload" -> result.success(UpdateDownloads.pendingInfo(this))
                "cancelDownload" -> {
                    UpdateDownloads.cancel(this)
                    result.success(null)
                }
                "takeOpen" -> {
                    result.success(pendingOpen)
                    pendingOpen = null
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Whether RepLiT's notifications show on this phone, those of [channelId]
     *  with them; and what keeps them quiet: "dnd" (Do not disturb),
     *  "channel" (this alert's own sound is off), "silent" (the phone's), or
     *  nothing. */
    private fun alerts(channelId: String?): Map<String, Any?> {
        val manager = getSystemService(NotificationManager::class.java)
        val channel =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && channelId != null) {
                manager?.getNotificationChannel(channelId)
            } else {
                null
            }
        var blocked = false
        var soundless = false
        var ringsThrough = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && channel != null) {
            blocked = channel.importance == NotificationManager.IMPORTANCE_NONE
            soundless = channel.sound == null ||
                channel.importance < NotificationManager.IMPORTANCE_DEFAULT
            ringsThrough = channel.canBypassDnd()
        }
        val doNotDisturb = when (manager?.currentInterruptionFilter) {
            NotificationManager.INTERRUPTION_FILTER_PRIORITY,
            NotificationManager.INTERRUPTION_FILTER_ALARMS,
            NotificationManager.INTERRUPTION_FILTER_NONE -> !ringsThrough
            else -> false
        }
        val audio = getSystemService(AudioManager::class.java)
        val silent = audio != null && (
            audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
                audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) == 0
            )
        return mapOf(
            "shown" to
                (NotificationManagerCompat.from(this).areNotificationsEnabled() && !blocked),
            "quiet" to when {
                doNotDisturb -> "dnd"
                soundless -> "channel"
                silent -> "silent"
                else -> null
            }
        )
    }

    /** The page of the phone's Settings for what [alerts] found in the way;
     *  RepLiT's own notifications for anything else. False when this phone has
     *  no such page. */
    private fun openAlertSettings(what: String?, channelId: String?): Boolean {
        val app = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.fromParts("package", packageName, null))
        val sound = Intent(Settings.ACTION_SOUND_SETTINGS)
        val pages = when {
            what == "dnd" -> listOf(Intent("android.settings.ZEN_MODE_SETTINGS"), sound)
            what == "silent" -> listOf(sound)
            Build.VERSION.SDK_INT < Build.VERSION_CODES.O -> listOf(app)
            what == "channel" || blockedAlone(channelId) -> listOf(
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, channelId),
                app
            )
            else -> listOf(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                app
            )
        }
        for (page in pages) {
            try {
                startActivity(page)
                return true
            } catch (_: ActivityNotFoundException) {
                // The next one.
            } catch (_: SecurityException) {
                // The next one.
            }
        }
        return false
    }

    /** The notifications show, only those of [channelId] do not. */
    private fun blockedAlone(channelId: String?): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && channelId != null &&
            NotificationManagerCompat.from(this).areNotificationsEnabled() &&
            getSystemService(NotificationManager::class.java)
                ?.getNotificationChannel(channelId)?.importance ==
            NotificationManager.IMPORTANCE_NONE

    /** Who waits for the answer to the question below. */
    private var exactAsked: MethodChannel.Result? = null

    private fun mayUseExactLocation(): Boolean =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    /** Android 12 lets a person share the approximate location only, and asks
     *  them about the exact one when an app asks for both again. Before that
     *  there is no such choice. */
    private fun askForExactLocation(result: MethodChannel.Result) {
        if (mayUseExactLocation() || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return result.success(mayUseExactLocation())
        }
        exactAsked?.success(false)
        exactAsked = result
        requestPermissions(
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION
            ),
            ASK_EXACT_LOCATION
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode != ASK_EXACT_LOCATION) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
            return
        }
        exactAsked?.success(mayUseExactLocation())
        exactAsked = null
    }

    /** An alert tapped with RepLiT already running; or the "downloaded"
     *  notification: Dart opens Check for updates. */
    override fun onNewIntent(intent: Intent) {
        AlertTap.read(this, intent)
        super.onNewIntent(intent)
        setIntent(intent)
        val open = intent.getStringExtra(UpdateDownloads.EXTRA_OPEN) ?: return
        val channel = updatesChannel
        if (channel != null) channel.invokeMethod("open", open) else pendingOpen = open
    }

    /** The phone's vibrator; null when it has none. */
    private fun vibrator(): Vibrator? {
        val vibrator: Vibrator? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(VibratorManager::class.java)?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(VIBRATOR_SERVICE) as? Vibrator
            }
        return if (vibrator != null && vibrator.hasVibrator()) vibrator else null
    }

    /** What a touch feels like, by the names in lib/alerts/touch.dart. The
     *  tick and the firm tap are the phone maker's own, made for its motor;
     *  the others are the same on every phone. False before Android 8. */
    private fun touch(name: String?): Boolean {
        val vibrator = vibrator() ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val effect = when (name) {
            "tick" -> makersOwn(VibrationEffect.EFFECT_TICK, 12L)
            "firm" -> makersOwn(VibrationEffect.EFFECT_HEAVY_CLICK, 28L)
            "sent" -> VibrationEffect.createWaveform(longArrayOf(0, 24, 70, 48), -1)
            "problem" ->
                VibrationEffect.createWaveform(longArrayOf(0, 70, 50, 70, 50, 70), -1)
            "held" -> VibrationEffect.createWaveform(longArrayOf(0, 35, 60, 80), -1)
            else -> return false
        }
        feel(vibrator, effect)
        return true
    }

    /** One of the phone maker's own effects, or before Android 10 a single
     *  vibration of [ms] milliseconds. */
    private fun makersOwn(effect: Int, ms: Long): VibrationEffect =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            VibrationEffect.createPredefined(effect)
        } else {
            VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE)
        }

    /** One vibration of [ms] milliseconds under a button that is held, barely
     *  there at first and stronger towards its end. A phone that cannot vary
     *  its strength hums in short beats, which grow longer and closer. */
    private fun hum(ms: Long): Boolean {
        val vibrator = vibrator() ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val effect = if (vibrator.hasAmplitudeControl()) {
            val steps = (ms / HUM_STEP).toInt().coerceAtLeast(2)
            VibrationEffect.createWaveform(
                LongArray(steps) { HUM_STEP },
                IntArray(steps) { HUM_FROM + (HUM_TO - HUM_FROM) * it / (steps - 1) },
                -1
            )
        } else {
            val beats = ArrayList<Long>()
            beats.add(0L)
            var at = 0L
            while (at < ms) {
                val done = at.toDouble() / ms
                val on = (6 + 14 * done).toLong()
                val off = (34 - 16 * done).toLong()
                beats.add(on)
                beats.add(off)
                at += on + off
            }
            VibrationEffect.createWaveform(beats.toLongArray(), -1)
        }
        feel(vibrator, effect)
        return true
    }

    /** Plays [effect] as the feedback of a touch, which the phone's own touch
     *  feedback setting turns off or down. */
    private fun feel(vibrator: Vibrator, effect: VibrationEffect) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(
                effect,
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH)
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            vibrator.vibrate(
                effect,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .build()
            )
        }
    }

    /** Vibrate once through [pattern] (off, on, off, on … in milliseconds).
     *  False when the phone has no vibrator. */
    private fun vibrate(pattern: List<Number>?): Boolean {
        val timings = (pattern ?: listOf(0, 600, 250, 600, 250, 600))
            .map { it.toLong() }
            .toLongArray()
        val vibrator = vibrator() ?: return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(timings, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings, -1)
        }
        return true
    }

    /** Where a downloaded update waits: files/updates on the app's external
     *  storage, where DownloadManager can write (v1.12.48); cache/updates on a
     *  phone without one. The updates FileProvider shares both
     *  (res/xml/update_paths.xml). An APK left in cache/updates by an earlier
     *  version goes. */
    private fun updatesDir(): File {
        val legacy = File(cacheDir, "updates")
        val external = UpdateDownloads.dir(this) ?: return legacy.apply { mkdirs() }
        if (legacy.exists()) legacy.deleteRecursively()
        return external
    }

    /** Check the downloaded APK against the release's SHA-256, off the main
     *  thread, then open Android's installer on it. The first time, Android
     *  also asks to allow installs from RepLiT, then carries on. */
    private fun installUpdate(path: String?, sha256: String?, result: MethodChannel.Result) {
        val dir = updatesDir().canonicalFile
        val apk = path?.let { File(it).canonicalFile }
        if (apk == null || apk.parentFile != dir || !apk.isFile || sha256.isNullOrBlank()) {
            return result.error("DOWNLOAD_FAILURE", "No downloaded update to install.", null)
        }
        Thread {
            val matches = try {
                sha256.equals(sha256Of(apk), ignoreCase = true)
            } catch (e: IOException) {
                false
            }
            runOnUiThread {
                if (!matches) {
                    apk.delete()
                    result.error("CORRUPT", "The download does not match the release.", null)
                    return@runOnUiThread
                }
                try {
                    val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                    startActivity(
                        Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_ACTIVITY_NEW_TASK
                            )
                    )
                    // Handed over: the background download, and its
                    // "downloaded" notification, are done with.
                    UpdateDownloads.forget(this)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INSTALLATION_FAILURE", e.message, null)
                }
            }
        }.start()
    }

    private fun sha256Of(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** The "Developer options" switch at the top of that Settings page. */
    /**
     * Opens Gmail, or the phone's email app, at the inbox: Gmail first for a
     * Gmail address, each falling back to the other. False when neither
     * opens. Starting an activity needs no <queries> entry on Android 11+.
     */
    private fun openMailApp(gmailFirst: Boolean): Boolean {
        val gmail = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage("com.google.android.gm")
        val mail = Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)
        for (intent in if (gmailFirst) listOf(gmail, mail) else listOf(mail, gmail)) {
            try {
                startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: ActivityNotFoundException) {
                // Not on this phone: the other one.
            } catch (e: SecurityException) {
                // Not ours to open: the other one.
            }
        }
        return false
    }

    private fun developerOptionsOn(): Boolean =
        Settings.Global.getInt(
            contentResolver,
            Settings.Global.DEVELOPMENT_SETTINGS_ENABLED,
            0
        ) != 0

    /** "USB debugging", inside Developer options. */
    private fun usbDebuggingOn(): Boolean =
        Settings.Global.getInt(
            contentResolver,
            Settings.Global.ADB_ENABLED,
            0
        ) != 0

    companion object {
        private const val ASK_EXACT_LOCATION = 4117

        /** The hum under a held button: its steps in milliseconds, and its
         *  strength from the first to the last, of 255. */
        private const val HUM_STEP = 50L
        private const val HUM_FROM = 28
        private const val HUM_TO = 120
    }
}
