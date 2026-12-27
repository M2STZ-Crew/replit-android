package com.m2stz.replit

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentResolver
import android.content.Context
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build

/**
 * RepLiT's notification channels.
 *
 * Android fixes a channel's sound and vibration when it is first made, so
 * a new recording, or a channel that plays the wrong one, needs a new id
 * (the server names the same ids: app/integrations/fcm.py in
 * replit-backend, SOUND_CHANNELS_V2).
 *
 * v1.12.42 (13 November 2026: "check all of the sounds and apply it to
 * the new. because we found some errors in sound"): every sound anew.
 * Channels made before v1.12.23 hold their recording by resource number,
 * and every file added to res/raw since renumbered the ones after it: on
 * a phone that had the app that early, "alert_medical" played fire out
 * and "alert_police" medical, and those ids were never made again. So
 * every sound channel this app ever made is deleted here, and each sound
 * gets a new channel that names its file, which no renumbering moves.
 * The recordings are the ones in NOTIFICATION SOUNDS, by who hears them:
 * staff the new incident of their agency (fire, police, medical,
 * barangay); residents a fire near them ("01 NEARBY INCIDENT"), the stages
 * of their report (02 to 05, rejected) and their National ID's result (ID
 * VERIFIED, ID NOT VERIFIED); everyone "New Update!" in their language.
 * Nothing plays the phone's own tone.
 *
 * v2.0.6: a request to BFP for a higher alarm, an alarm that was raised
 * and a fire code that asks for help have a recording of their own, in
 * English and in Filipino, where they rang as a new fire.
 *
 * v2.0.9: those three have a rhythm of their own as well (Rhythm in
 * lib/alerts/buzz.dart), so a crew can tell them from a new fire with the
 * phone in a pocket. Hence their new ids; all other channels stay.
 *
 * v2.0.12 (27 Dec 2026: "match their sound specifically on that function
 * only"): each recording is heard for what it says and nothing else, so
 * what has none of its own only vibrates. That is silent_ping, now also
 * for a push whose channel this phone does not have (AndroidManifest.xml):
 * "general_v1", which said "Nearby incident" for those, is gone.
 *
 * Made when the app is opened, and before the first alert if that comes
 * earlier, after an update ([AlertService]).
 */
object AlertChannels {

    fun create(context: Context) {

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val manager =
            context.getSystemService(NotificationManager::class.java) ?: return

        // Every sound channel an earlier version made: some hold their
        // recording by number, and the server names none of them for this
        // version.
        for (id in RETIRED) manager.deleteNotificationChannel(id)

        // Audio configuration.
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        // Android raw audio resource URI, by name:
        // android.resource://com.m2stz.replit/raw/sound_fire.
        fun sound(raw: Int): Uri =
            Uri.parse(
                "${ContentResolver.SCHEME_ANDROID_RESOURCE}://${context.packageName}/" +
                    "raw/${context.resources.getResourceEntryName(raw)}"
            )

        // A channel that plays [raw] and vibrates in [rhythm]; an urgent one
        // also lights up and shows on the lock screen.
        fun channel(
            id: String,
            name: String,
            about: String,
            raw: Int,
            urgent: Boolean = false,
            rhythm: LongArray = longArrayOf(0, 600, 250, 600, 250, 600)
        ) = NotificationChannel(
            id,
            name,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = about

            setSound(sound(raw), attributes)

            enableVibration(true)

            vibrationPattern = rhythm

            if (urgent) {
                enableLights(true)

                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        }

        // News without a recording of its own: vibration only
        // (Rhythm.quiet in lib/alerts/buzz.dart).
        val silent = NotificationChannel(
            "silent_ping",
            "Vibration only",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description =
                "Reminders, requests at a fire and other news without a sound."

            setSound(null, null)

            enableVibration(true)

            vibrationPattern = longArrayOf(0, 400, 200, 400)

            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        // Rhythm.help and Rhythm.raised in lib/alerts/buzz.dart.
        val help = longArrayOf(0, 120, 90, 120, 90, 480)
        val raised = longArrayOf(0, 260, 110, 260, 110, 260, 110, 260)

        val stage = "Updates about a fire incident you reported."
        val nationalId = "The result of your National ID check."
        val update = "A new version of RepLiT is ready to install."

        manager.createNotificationChannels(
            listOf(
                // Staff: a new incident, in their agency's recording.
                channel(
                    "alert_fire_v2",
                    "Fire alerts",
                    "Fires, for Fire Volunteers and BFP.",
                    R.raw.sound_fire,
                    urgent = true
                ),
                channel(
                    "alert_police_v2",
                    "Police alerts",
                    "Incidents that asked for the police.",
                    R.raw.sound_police,
                    urgent = true
                ),
                channel(
                    "alert_medical_v2",
                    "Medical alerts",
                    "Incidents that asked for a medical team.",
                    R.raw.sound_medical,
                    urgent = true
                ),
                channel(
                    "alert_barangay_v2",
                    "Barangay alerts",
                    "Incidents that asked for the barangay.",
                    R.raw.sound_barangay,
                    urgent = true
                ),

                // Staff: an escalation, and a fire code that asks for help,
                // in their language (v2.0.6).
                channel(
                    "alarm_request_en_v2",
                    "Alarm escalation requests (English)",
                    "Someone at a fire asks BFP for a higher alarm.",
                    R.raw.sound_alarm_request_en,
                    urgent = true,
                    rhythm = help
                ),
                channel(
                    "alarm_request_tl_v2",
                    "Alarm escalation requests (Tagalog)",
                    "Someone at a fire asks BFP for a higher alarm.",
                    R.raw.sound_alarm_request_tl,
                    urgent = true,
                    rhythm = help
                ),
                channel(
                    "alarm_raised_en_v2",
                    "Alarm raised (English)",
                    "BFP raised the alarm of a fire you are on.",
                    R.raw.sound_alarm_raised_en,
                    urgent = true,
                    rhythm = raised
                ),
                channel(
                    "alarm_raised_tl_v2",
                    "Alarm raised (Tagalog)",
                    "BFP raised the alarm of a fire you are on.",
                    R.raw.sound_alarm_raised_tl,
                    urgent = true,
                    rhythm = raised
                ),
                channel(
                    "fire_code_en_v2",
                    "Fire codes (English)",
                    "A crew needs water, more units or a medical team.",
                    R.raw.sound_fire_code_en,
                    urgent = true,
                    rhythm = help
                ),
                channel(
                    "fire_code_tl_v2",
                    "Fire codes (Tagalog)",
                    "A crew needs water, more units or a medical team.",
                    R.raw.sound_fire_code_tl,
                    urgent = true,
                    rhythm = help
                ),

                // Residents: a fire near them.
                channel(
                    "citizen_nearby_v1",
                    "Fires near you",
                    "A fire reported near you.",
                    R.raw.sound_citizen,
                    urgent = true
                ),

                // Residents: a fire verified farther away (v1.12.53: "create a
                // placeholder for voice for far incidents (outside 100m). and
                // remain the sound of near incident"), in their language. The
                // placeholders are replaced under the same file names.
                channel(
                    "citizen_far_en_v1",
                    "Fires verified (English)",
                    "A fire responders verified, anywhere in the city.",
                    R.raw.sound_far_en
                ),
                channel(
                    "citizen_far_tl_v1",
                    "Fires verified (Tagalog)",
                    "A fire responders verified, anywhere in the city.",
                    R.raw.sound_far_tl
                ),

                // Residents: the stages of their report.
                channel("citizen_verified_v4", "Report acknowledged", stage, R.raw.sound_verified),
                channel("citizen_on_route_v3", "Responders on route", stage, R.raw.sound_on_route),
                channel("citizen_on_scene_v3", "Responders on scene", stage, R.raw.sound_on_scene),
                channel("citizen_fire_out_v3", "Fire out", stage, R.raw.sound_fire_out),
                channel("citizen_rejected_v3", "Report rejected", stage, R.raw.sound_rejected),

                // Residents: their National ID's result.
                channel("id_verified_v1", "National ID verified", nationalId, R.raw.sound_id_verified),
                channel("id_rejected_v1", "National ID not verified", nationalId, R.raw.sound_id_rejected),

                // Everyone: "New Update!" in their language (made by name in
                // v1.12.38, so they stay).
                channel("app_update_en_v1", "App updates (English)", update, R.raw.update_en),
                channel("app_update_tl_v1", "App updates (Tagalog)", update, R.raw.update_tl),

                silent
            )
        )
    }

    /** Every sound channel an earlier version of the app made. */
    private val RETIRED = listOf(
        "fire_alerts",
        "alert_fire",
        "alert_police",
        "alert_medical",
        "alert_barangay",
        "citizen_updates",
        "citizen_updates_v2",
        "citizen_verified_v1",
        "citizen_verified_v2",
        "citizen_verified_v3",
        "citizen_on_route_v1",
        "citizen_on_route_v2",
        "citizen_on_scene_v1",
        "citizen_on_scene_v2",
        "citizen_fire_out_v1",
        "citizen_fire_out_v2",
        "citizen_rejected_v1",
        "citizen_rejected_v2",
        "updates",
        "updates_v2",
        "app_updates_v1",
        "alarm_request_en_v1",
        "alarm_request_tl_v1",
        "alarm_raised_en_v1",
        "alarm_raised_tl_v1",
        "fire_code_en_v1",
        "fire_code_tl_v1",
        "general_v1"
    )
}
