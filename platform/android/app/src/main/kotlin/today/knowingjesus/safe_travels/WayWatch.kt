// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject

/**
 * The way of one's own flight while the screen is off. It starts only from the open app, after a tap on the
 * location sign, shows a notification with "Stop" the whole time, and ends by itself after the landing.
 * Only the satellite receiver is used. The places are written locked, for the app alone, and never sent.
 */
class WayWatch : Service() {
    private val hand = Handler(Looper.getMainLooper())
    private val places by lazy { getSystemService(Context.LOCATION_SERVICE) as LocationManager }
    private var lock: PowerManager.WakeLock? = null
    private var key = ""
    private var until = 0L
    private var flew = false
    private var slow = 0
    private var listening = false

    private val listener = object : LocationListener {
        override fun onLocationChanged(l: Location) = took(l)

        // Older versions of Android call these, and stop when they are missing.
        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(p: String?, s: Int, e: Bundle?) {}
        override fun onProviderEnabled(p: String) {}
        override fun onProviderDisabled(p: String) {}
    }

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        if (i == null || i.action == STOP) {
            end()
            return START_NOT_STICKY
        }
        key = i.getStringExtra("key") ?: ""
        until = i.getLongExtra("until", 0L)
        flew = false
        slow = 0
        try {
            val n = note(i.getStringExtra("name") ?: "")
            if (Build.VERSION.SDK_INT >= 29) startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            else startForeground(ID, n)
        } catch (_: Exception) {
            // Without the permission, or not from the open app: then it does not run.
            end()
            return START_NOT_STICKY
        }
        if (key.isEmpty() || checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            end()
            return START_NOT_STICKY
        }
        if (lock == null) {
            lock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SafeTravels:way").also { it.setReferenceCounted(false) }
        }
        lock?.acquire(LONGEST)
        running = true
        seek()
        return START_NOT_STICKY
    }

    /** The first search may take long. Where nothing is heard, the receiver rests and tries again. */
    private fun seek() {
        hand.removeCallbacksAndMessages(null)
        if (System.currentTimeMillis() > until) return end()
        try {
            if (!listening && places.allProviders.contains(LocationManager.GPS_PROVIDER)) {
                places.requestLocationUpdates(LocationManager.GPS_PROVIDER, 2000L, 0f, listener, mainLooper)
                listening = true
            }
        } catch (_: SecurityException) {
            return end()
        }
        hand.postDelayed({ rest(IDLE) }, SEARCH)
    }

    private fun rest(ms: Long) {
        quiet()
        hand.removeCallbacksAndMessages(null)
        hand.postDelayed({ seek() }, ms)
    }

    private fun quiet() {
        if (listening) places.removeUpdates(listener)
        listening = false
    }

    private fun took(l: Location) {
        if (!running || l.hasAccuracy() && l.accuracy > 200f) return
        last = l
        val kmh = if (l.hasSpeed()) l.speed * 3.6 else Double.NaN
        if (kmh > 250) flew = true
        // Landed: it was fast, and now it is slow three times, minutes apart.
        slow = if (flew && kmh < 60) slow + 1 else 0
        if (kmh > 180 || kmh.isNaN() && l.hasAltitude() && l.altitude > 2800) {
            add(
                this, key, JSONArray().put(l.latitude).put(l.longitude).put(l.time / 1000)
                    .put(if (kmh.isNaN()) JSONObject.NULL else kmh)
                    .put(if (l.hasAltitude()) l.altitude else JSONObject.NULL)
            )
        }
        if (slow >= 3) return end()
        rest(EVERY)
    }

    private fun note(name: String): Notification {
        if (Build.VERSION.SDK_INT >= 26) {
            val c = NotificationChannel("way", Words.get(this, "The way you fly"), NotificationManager.IMPORTANCE_LOW)
            c.lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(c)
        }
        val stop = PendingIntent.getService(
            this, 3, Intent(this, WayWatch::class.java).setAction(STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE
        )
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "way") else Notification.Builder(this)
        val body = Words.get(this, "Your way is kept on this phone, also with the screen off. It ends after the landing.")
        return b.setSmallIcon(R.drawable.ic_stat_plane)
            .setContentTitle(Words.get(this, "The way you fly") + if (name.isEmpty()) "" else ": $name")
            .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body))
            .setOngoing(true).setShowWhen(false).setContentIntent(open)
            .addAction(Notification.Action.Builder(null as android.graphics.drawable.Icon?, Words.get(this, "Stop"), stop).build())
            .build()
    }

    private fun end() {
        running = false
        last = null
        hand.removeCallbacksAndMessages(null)
        quiet()
        if (lock?.isHeld == true) lock?.release()
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        last = null
        hand.removeCallbacksAndMessages(null)
        quiet()
        if (lock?.isHeld == true) lock?.release()
        super.onDestroy()
    }

    companion object {
        private const val ID = 12
        private const val STOP = "stop"
        private const val EVERY = 120_000L
        private const val SEARCH = 600_000L
        private const val IDLE = 300_000L
        private const val LONGEST = 24 * 3600_000L

        @Volatile
        var running = false

        /** The newest place, so that the app has it at once when it is opened. */
        @Volatile
        var last: Location? = null

        /** Two flights after each other are kept apart by their key. */
        @Synchronized
        private fun add(c: Context, key: String, place: JSONArray) {
            val l = Kept.read(c, "way")?.optJSONArray("items") ?: JSONArray()
            l.put(JSONArray().put(key).put(place))
            Kept.save(c, "way", l.toString(), false)
            // Only that it happened, never where.
            android.util.Log.i("WayWatch", "kept one place")
        }

        /** Hands the places to the app, which keeps them with the trip from then on. */
        @Synchronized
        fun take(c: Context): String {
            val l = Kept.read(c, "way")?.optJSONArray("items") ?: return "[]"
            Kept.clear(c, "way")
            android.util.Log.i("WayWatch", "handed over ${l.length()}")
            return l.toString()
        }
    }
}
