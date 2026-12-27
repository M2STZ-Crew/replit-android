package com.m2stz.replit

import android.app.ActivityManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import android.util.Log
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import com.google.firebase.messaging.CommonNotificationBuilder
import com.google.firebase.messaging.CommonNotificationBuilder.DisplayNotificationInfo
import com.google.firebase.messaging.NotificationParams
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/**
 * Shows the alerts that come while RepLiT is closed, so that each one is
 * heard (v2.0.12; 27 Dec 2026: "the sound isn't responsive to every cycle
 * (especially in notification").
 *
 * Firebase showed them by itself until then. But a new notification cuts off
 * the recording of the one before, and a phone with Android's notification
 * cooldown (Android 15 and later) plays an alert within a minute of the last
 * one at 30% of the volume, and one right after that not at all: of Report
 * acknowledged, On route and On scene, one was heard. Here an alert waits
 * until the one before has ended, and those about a live fire say that they
 * are alarms, which the cooldown lets through.
 *
 * The notification stays Firebase's own: its words, icon, tag and tap. If it
 * cannot be made here, Firebase shows it as before. While the app is open,
 * Dart has the message (lib/api/push_service.dart, lib/alerts/ringer.dart).
 * Several are bundled here too, so that a tap on the bundle opens the newest
 * ([AlertTap]).
 */
class AlertService : FlutterFirebaseMessagingService() {

    /** An alert, and the bundle for it and those that are there already. */
    private class Ready(val alert: DisplayNotificationInfo, val bundle: Notification)

    /** The message being handled, ready to show. */
    private var ready: Ready? = null

    override fun handleIntent(intent: Intent) {
        ready = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) notificationOf(intent) else null
        if (ready != null) {
            // Without these Firebase does not show it: it checks that the
            // message is no repeat and hands it to onMessageReceived.
            intent.removeExtra("gcm.n.e")
            intent.removeExtra("gcm.notification.e")
        }
        super.handleIntent(intent)
        ready = null
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val ready = ready ?: return super.onMessageReceived(message)
        val alert = ready.alert
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) waitForTurn(message.sentTime)
        val manager = getSystemService(NotificationManager::class.java)
        if (AlertTap.shown(manager).any { it.tag != alert.tag }) {
            manager.notify(AlertTap.BUNDLE, 0, ready.bundle)
        }
        manager.notify(alert.tag, alert.id, alert.notificationBuilder.build())
        lastShown = SystemClock.elapsedRealtime()
    }

    /** What Firebase would show for this message; null: leave it to Firebase. */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun notificationOf(intent: Intent): Ready? = try {
        val extras = intent.extras ?: Bundle.EMPTY
        if (!NotificationParams.isNotification(extras) || appIsOpen()) {
            null
        } else {
            val params = NotificationParams(extras)
            val manager = getSystemService(NotificationManager::class.java)
            // The app was updated and not opened since.
            if (manager.getNotificationChannel(params.notificationChannelId ?: "") == null) {
                AlertChannels.create(this)
            }
            val defaults = packageManager
                .getApplicationInfo(packageName, PackageManager.GET_META_DATA)
                .metaData ?: Bundle.EMPTY
            val channel = CommonNotificationBuilder.getOrCreateChannel(
                this,
                params.notificationChannelId,
                defaults
            )
            val make = {
                CommonNotificationBuilder
                    .createNotificationInfo(this, this, params, channel, defaults)
                    .apply { notificationBuilder.setGroup(AlertTap.BUNDLE) }
            }
            val message = extras.getString(AlertTap.MESSAGE) ?: extras.getString("message_id")
            val alert = make()
            alert.notificationBuilder
                .addExtras(Bundle().apply { putString(AlertTap.MESSAGE, message) })
            // "Do not disturb" lets alarms through where the person allows
            // them. It keeps RepLiT quiet, as before.
            val disturb = manager.currentInterruptionFilter ==
                NotificationManager.INTERRUPTION_FILTER_ALL
            if (disturb && extras.getString("type") in LIVE_FIRE) {
                alert.notificationBuilder.setCategory(NotificationCompat.CATEGORY_ALARM)
            }
            val bundle = make().notificationBuilder
                .setGroupSummary(true)
                // Only the alerts in it are heard.
                .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
                .setContentIntent(AlertTap.onBundle(this))
                .setAutoCancel(false)
                .build()
            Ready(alert, bundle)
        }
    } catch (error: Exception) {
        Log.w(TAG, "Firebase shows this alert itself", error)
        null
    }

    /** The app is on the screen, as Firebase decides it. */
    private fun appIsOpen(): Boolean {
        if (getSystemService(KeyguardManager::class.java).isKeyguardLocked) return false
        return getSystemService(ActivityManager::class.java).runningAppProcesses.orEmpty().any {
            it.pid == Process.myPid() &&
                it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
        }
    }

    /**
     * Waits until the alert before has been felt and heard to its end, on
     * Firebase's own thread, which takes one message after the other.
     *
     * Not for alerts that the phone missed while it had no signal: they come
     * all at once, and the last one is what is happening now.
     */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun waitForTurn(sentAt: Long) {
        if (System.currentTimeMillis() - sentAt > MISSED) return
        val audio = getSystemService(AudioManager::class.java)
        while (true) {
            val since = SystemClock.elapsedRealtime() - lastShown
            if (since >= LONGEST_SOUND) return
            if (since >= LONGEST_RHYTHM && !isSounding(audio)) return
            SystemClock.sleep(100)
        }
    }

    /** Whether a notification is heard now. */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun isSounding(audio: AudioManager): Boolean =
        audio.activePlaybackConfigurations.any {
            it.audioAttributes.usage == AudioAttributes.USAGE_NOTIFICATION_EVENT
        }

    private companion object {
        const val TAG = "AlertService"

        /** Alerts about a fire, from the first to "Fire out", for those near
         *  it, those who reported it and the crews. */
        val LIVE_FIRE = setOf(
            "incident_new",
            "incident_reminder",
            "neighborhood_alert",
            "nearby_fire_out",
            "incident_update",
            "alarm_request",
            "alarm_request_answered",
            "alarm_raised",
            "fire_code",
            "help_requested"
        )

        /** Longer than any rhythm in AlertChannels, with a pause after it. */
        const val LONGEST_RHYTHM = 2_600L

        /** Longer than any recording: no alert waits more than this for the
         *  one before. */
        const val LONGEST_SOUND = 8_000L

        /** Sent this long ago, an alert is one that the phone missed. */
        const val MISSED = 60_000L

        /** When the last alert was shown, by the phone's running clock. */
        var lastShown = -LONGEST_SOUND
    }
}
