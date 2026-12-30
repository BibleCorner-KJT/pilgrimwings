// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/**
 * Called by Android at the moments the app asked for: a reminder the evening before a flight, and six
 * hours before departure to start watching. A locked copy is kept for after a restart of the phone.
 * A "card" is the next flight itself: it stays among the notifications and counts down to the departure.
 */
class Wake : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        i.getStringExtra("wake")?.let { return WakeRing.start(c, it) }
        i.getStringExtra("card")?.let { return card(c, JSONObject(it)) }
        val item = i.getStringExtra("item")
        if (item != null) {
            val s = Intent(c, FlightWatch::class.java).putExtra("items", "[$item]")
                .putExtra("add", true).putExtra("backup", i.getBooleanExtra("backup", true))
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(s) else c.startService(s)
            } catch (_: Exception) {
                say(c, Words.get(c, "Your flight is today"), Words.get(c, "Open PilgrimWings to follow it."))
            }
            return
        }
        say(c, i.getStringExtra("title") ?: return, i.getStringExtra("body") ?: "")
    }

    companion object {
    fun say(c: Context, title: String, body: String) {
        FlightWatch.channels(c)
        val open = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE
        )
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, "flights") else Notification.Builder(c)
        (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(
            title.hashCode(),
            b.setSmallIcon(R.drawable.ic_stat_plane).setContentTitle(title).setContentText(body)
                .setContentIntent(open).setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE).build()
        )
    }

        private const val CARD = "card"

        /** The flight with its countdown. Android runs the clock by itself and takes the card away in the end. */
        fun card(c: Context, j: JSONObject) {
            val left = j.getLong("until") - System.currentTimeMillis()
            if (left <= 0) return
            FlightWatch.channels(c)
            val open = PendingIntent.getActivity(
                c, 0, Intent(c, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE
            )
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, "flight") else Notification.Builder(c)
            b.setSmallIcon(R.drawable.ic_stat_plane).setContentTitle(j.getString("title")).setContentText(j.optString("body"))
                .setStyle(Notification.BigTextStyle().bigText(j.optString("more")))
                .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true)
                .setWhen(j.getLong("when")).setShowWhen(true).setUsesChronometer(true)
                .setCategory(Notification.CATEGORY_EVENT)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
            if (Build.VERSION.SDK_INT >= 24) b.setChronometerCountDown(true)
            if (Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(left)
            (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(CARD, j.getString("id").hashCode(), b.build())
        }

        private const val FIRST = 100
        private const val MOST = 60

        fun plan(c: Context, json: String, backup: Boolean) {
            Kept.save(c, "plan", json, backup)
            val m = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            for (n in 0 until MOST) {
                PendingIntent.getBroadcast(
                    c, FIRST + n, Intent(c, Wake::class.java),
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                )?.let { m.cancel(it); it.cancel() }
            }
            val l = JSONArray(json)
            // The card of a flight that was removed, changed or switched off goes away.
            val keep = HashSet<Int>()
            for (n in 0 until l.length()) l.getJSONObject(n).optJSONObject("card")?.let { keep.add(it.getString("id").hashCode()) }
            val shade = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= 23) for (x in shade.activeNotifications) if (x.tag == CARD && x.id !in keep) shade.cancel(CARD, x.id)
            val exact = Build.VERSION.SDK_INT < 31 || m.canScheduleExactAlarms()
            for (n in 0 until minOf(l.length(), MOST)) {
                val j = l.getJSONObject(n)
                val flight = j.optJSONObject("card")
                if (flight != null && j.getLong("at") <= System.currentTimeMillis()) {
                    card(c, flight)
                    continue
                }
                val ring = j.optJSONObject("wake")
                if (ring != null) {
                    WakeRing.plan(c, j.getLong("at"), ring.toString(), FIRST + n)
                    continue
                }
                val i = Intent(c, Wake::class.java).putExtra("backup", backup)
                flight?.let { i.putExtra("card", it.toString()) }
                j.optJSONObject("item")?.let { i.putExtra("item", it.toString()) }
                if (j.has("title")) i.putExtra("title", j.getString("title")).putExtra("body", j.optString("body"))
                val p = PendingIntent.getBroadcast(
                    c, FIRST + n, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val at = j.getLong("at")
                if (exact) m.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p)
                else m.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p)
            }
        }
    }
}
