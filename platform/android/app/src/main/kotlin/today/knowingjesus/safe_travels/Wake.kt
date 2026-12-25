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

/**
 * Called by Android at the moments the app asked for: a reminder the evening before a flight, and six
 * hours before departure to start watching. A locked copy is kept for after a restart of the phone.
 */
class Wake : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val item = i.getStringExtra("item")
        if (item != null) {
            val s = Intent(c, FlightWatch::class.java).putExtra("items", "[$item]")
                .putExtra("add", true).putExtra("backup", i.getBooleanExtra("backup", true))
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(s) else c.startService(s)
            } catch (_: Exception) {
                say(c, Words.get(c, "Your flight is today"), Words.get(c, "Open Safe Travels to follow it."))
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
            val exact = Build.VERSION.SDK_INT < 31 || m.canScheduleExactAlarms()
            for (n in 0 until minOf(l.length(), MOST)) {
                val j = l.getJSONObject(n)
                val i = Intent(c, Wake::class.java).putExtra("backup", backup)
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
