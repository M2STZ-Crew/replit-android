package com.m2stz.replit

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.service.notification.StatusBarNotification

/**
 * Which alert was tapped (v2.0.12; 27 Dec 2026: "I've encountered some
 * notification bug").
 *
 * Firebase's plugin opens the alert that is named on the intent RepLiT was
 * opened with. Twice that was the wrong one, or none:
 *
 * - Android bundles several alerts, and a tap on its bundle opened the app and
 *   nothing more, with every alert in it gone: "Is there a fire near you?" was
 *   not asked if "Fire out" of an older fire was still there. RepLiT's alerts
 *   have a bundle of their own, and a tap on it opens the newest in it.
 * - Android keeps the intent, and gives it to the app again when it had closed
 *   it meanwhile. The alert that once started RepLiT came up each time RepLiT
 *   was opened, answered or not.
 */
object AlertTap {
    /** The group RepLiT's alerts are in, the tag of the bundle they are shown
     *  under, and on the intent of a tap on that bundle. */
    const val BUNDLE = "alerts"

    /** Firebase's name for an alert's message, on the intent of a tap on it. */
    const val MESSAGE = "google.message_id"

    /** RepLiT's alerts in the shade, without their bundle. */
    fun shown(manager: NotificationManager): List<StatusBarNotification> =
        manager.activeNotifications.filter {
            it.notification.group == BUNDLE && it.tag != BUNDLE
        }

    /** What a tap on the bundle does: open RepLiT, which then sees what is in
     *  it. */
    fun onBundle(context: Context): PendingIntent? {
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: return null
        return PendingIntent.getActivity(
            context,
            0,
            open.putExtra(BUNDLE, true).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    /** Names on [intent], which RepLiT was opened with, the alert to open.
     *  [again]: Android gives it to the app a second time. */
    fun read(context: Context, intent: Intent, again: Boolean = false) {
        if (again) {
            // Firebase looks for either.
            intent.removeExtra(MESSAGE)
            intent.removeExtra("message_id")
            return
        }
        if (!intent.hasExtra(BUNDLE)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val alerts = shown(manager)
        alerts.maxByOrNull { it.postTime }
            ?.let { intent.putExtra(MESSAGE, it.notification.extras.getString(MESSAGE)) }
        // They go, as with a tap on Android's bundle.
        alerts.forEach { manager.cancel(it.tag, it.id) }
        manager.cancel(BUNDLE, 0)
    }
}
