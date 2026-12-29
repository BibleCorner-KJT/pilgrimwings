// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Watches the followed flights while the app is closed, with a visible notification the whole time.
 * It asks the same public networks as the app, only for those flights, keeps only a locked list of them, and
 * ends by itself after landing.
 */
class FlightWatch : Service() {
    private class Item(j: JSONObject) {
        val what: String = j.getString("what")
        val id: String = j.getString("id")
        val name: String = j.getString("name")
        val place: String = j.optString("place")
        val lat = j.optDouble("lat")
        val lon = j.optDouble("lon")
        var flying: Boolean? = null
        var ground = 0
        var air = 0
        var seen = 0L
        var lastAlt = 0.0
        var lastKm = Double.NaN
        var minutes = 999
        var told30 = false
        var toldLost = false
        var done = false
        // Set for a flight from a ticket that has not left yet.
        val dep = j.optLong("dep", 0L)
        val fromPlace: String = j.optString("fromPlace")
        val fromLat = j.optDouble("fromLat")
        val fromLon = j.optDouble("fromLon")
        val inbound: Set<String> = j.optJSONArray("inbound")?.let { l -> (0 until l.length()).map { l.getString(it) }.toSet() } ?: emptySet()
        val coming = mutableSetOf<String>()
        var toldInbound = false
        var toldHere = false
        var toldLate = false
        val waiting get() = dep > 0 && flying != true && System.currentTimeMillis() < dep + 5 * 3600_000L
        val key get() = "$what:$id"
    }

    /** The same introduction as the app itself, with the version that is installed. */
    private val agent by lazy {
        "SafeTravels/${packageManager.getPackageInfo(packageName, 0).versionName} (+https://knowingjesus.today)"
    }
    private lateinit var thread: HandlerThread
    private lateinit var work: Handler
    private var lock: PowerManager.WakeLock? = null
    private var items = listOf<Item>()
    private var backup = true
    private var began = 0L

    override fun onBind(i: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        thread = HandlerThread("flights").also { it.start() }
        work = Handler(thread.looper)
        channels(this)
        lock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SafeTravels:flights")
    }

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        if (i?.action == STOP || i == null) {
            stop()
            return START_NOT_STICKY
        }
        val list = JSONArray(i.getStringExtra("items") ?: "[]")
        val add = i.getBooleanExtra("add", false)
        backup = i.getBooleanExtra("backup", true)
        if (add) {
            // Keep what was being watched and add the new flight to the copy for after a restart.
            val had = Kept.read(this, "watch")?.optJSONArray("items") ?: JSONArray()
            val all = JSONArray(list.toString())
            for (n in 0 until had.length()) {
                val h = had.getJSONObject(n)
                if ((0 until list.length()).none { list.getJSONObject(it).optString("id") == h.optString("id") }) all.put(h)
            }
            Kept.save(this, "watch", all.toString(), backup)
        }
        show("Starting")
        work.post {
            val old = items.associateBy { it.key }
            // What was already noticed about a flight is kept when the list changes.
            items = (0 until list.length()).map { n ->
                val fresh = Item(list.getJSONObject(n))
                old[fresh.key]?.let { o ->
                    fresh.flying = o.flying; fresh.seen = o.seen; fresh.told30 = o.told30
                    fresh.toldLost = o.toldLost; fresh.done = o.done; fresh.lastAlt = o.lastAlt
                    fresh.lastKm = o.lastKm; fresh.minutes = o.minutes
                    fresh.toldInbound = o.toldInbound; fresh.toldHere = o.toldHere; fresh.toldLate = o.toldLate; fresh.coming += o.coming
                }
                fresh
            }.let { new -> if (add) old.values.filter { o -> new.none { it.key == o.key } } + new else new }
            began = System.currentTimeMillis()
            work.removeCallbacksAndMessages(null)
            round()
        }
        return START_REDELIVER_INTENT
    }

    private fun stop() {
        Kept.clear(this, "watch")
        work.removeCallbacksAndMessages(null)
        if (lock?.isHeld == true) lock?.release()
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
    }

    override fun onDestroy() {
        if (lock?.isHeld == true) lock?.release()
        thread.quitSafely()
        super.onDestroy()
    }

    private fun round() {
        val left = items.filter { !it.done }
        if (left.isEmpty() || System.currentTimeMillis() - began > 30 * 3600_000L) return stop()
        for (f in left) {
            try {
                val a = ask(f)
                check(f, a)
                if (f.waiting) look(f, a)
            } catch (_: Exception) {
                // No connection: not knowing is never reported as anything else.
            }
            Thread.sleep(1200)
        }
        val open = items.filter { !it.done }
        if (open.isEmpty()) return stop()
        show(open.joinToString(", ") { it.name })
        val wait = when {
            open.any { it.ground == 1 || it.air == 1 } -> 25L
            open.any { it.flying == true && it.minutes < 40 } -> 60L
            open.any { it.flying == false } -> 90L
            open.any { it.waiting && System.currentTimeMillis() > it.dep - 100 * 60_000L } -> 90L
            else -> 240L
        }
        // Holds the phone awake only while waiting for the next question.
        lock?.acquire((wait + 60) * 1000)
        work.postDelayed({ round() }, wait * 1000)
    }

    /** Before departure: is the aircraft of this flight at the airport, or probably on its way there? */
    private fun look(f: Item, own: JSONObject?) {
        if (own != null && own.optString("alt_baro") == "ground" && !f.toldHere &&
            km(own.getDouble("lat"), own.getDouble("lon"), f.fromLat, f.fromLon) < 9
        ) {
            f.toldHere = true
            val reg = own.optString("r")
            tell(f, word("Your plane is at {0}", f.fromPlace), word("{0}: seen on the ground", f.name) + (if (reg.isEmpty()) "" else " ($reg)"))
        }
        if (f.toldHere || f.toldInbound || f.inbound.isEmpty()) return
        Thread.sleep(1200)
        val l = get("https://api.adsb.lol/v2/callsign/${f.inbound.joinToString(",")}")?.optJSONArray("ac") ?: return
        val now = System.currentTimeMillis()
        val onWay = mutableListOf<Pair<JSONObject, Int>>()
        for (n in 0 until l.length()) {
            val a = l.getJSONObject(n)
            val cs = a.optString("flight").trim()
            if (cs !in f.inbound || !a.has("lat")) continue
            if (a.optString("alt_baro") != "ground") {
                f.coming += cs
                val far = km(a.getDouble("lat"), a.getDouble("lon"), f.fromLat, f.fromLon)
                val v = a.optDouble("gs", 0.0) * 1.852
                if (v < 110) continue
                val m = (maxOf(0.0, far - 200) / v * 60 + minOf(far, 200.0) / 8 + 3).toInt()
                if (now + m * 60_000L < f.dep + 5 * 3600_000L) onWay += Pair(a, m)
            } else if (cs in f.coming && km(a.getDouble("lat"), a.getDouble("lon"), f.fromLat, f.fromLon) < 9) {
                f.toldInbound = true
                tell(f, word("The plane that probably flies {0} has landed", f.name), word("{0} is at {1}. This is a likely match, not a certain one.", cs, f.fromPlace))
                return
            }
        }
        // Too late to leave on time? Only said when there is a single candidate, and only once.
        val (a, m) = onWay.singleOrNull() ?: return
        val ready = now + (m + if (a.optString("category") == "A5") 80 else 50) * 60_000L
        val late = ((ready - f.dep) / 60_000L).toInt()
        if (late < 20 || f.toldLate) return
        f.toldLate = true
        val five = (late + 2) / 5 * 5
        tell(
            f, word("{0} may leave about {1} late", f.name, if (five < 60) "$five min" else "${five / 60} h ${five % 60} min"),
            word("The plane that probably flies it, {0}, is still on its way to {1}. Be there on time anyway: the airline can use another plane.", a.optString("flight").trim(), f.fromPlace)
        )
    }

    private fun get(u: String): JSONObject? {
        val c = URL(u).openConnection() as HttpURLConnection
        c.connectTimeout = 10_000
        c.readTimeout = 15_000
        c.setRequestProperty("User-Agent", agent)
        return try {
            if (c.responseCode != 200) null else JSONObject(c.inputStream.bufferedReader().readText())
        } finally {
            c.disconnect()
        }
    }

    /** The aircraft, or null when the networks answered but do not see it. */
    private fun ask(f: Item): JSONObject? {
        val urls = mutableListOf("https://api.adsb.lol/v2/${f.what}/${f.id}")
        if (backup) {
            val w = if (f.what == "reg") "registration" else f.what
            // The other network allows only some hundred questions a day.
            urls.add(0, "https://opendata.adsb.fi/api/v2/$w/${f.id}")
        }
        var answered = false
        for (u in urls) {
            try {
                val c = URL(u).openConnection() as HttpURLConnection
                c.connectTimeout = 10_000
                c.readTimeout = 15_000
                c.setRequestProperty("User-Agent", agent)
                try {
                    if (c.responseCode != 200) continue
                    val j = JSONObject(c.inputStream.bufferedReader().readText())
                    answered = true
                    val l = j.optJSONArray("ac") ?: continue
                    for (n in 0 until l.length()) {
                        val a = l.getJSONObject(n)
                        if (a.has("lat") && a.optDouble("seen_pos", 0.0) < 120) return a
                    }
                } finally {
                    c.disconnect()
                }
            } catch (_: Exception) {
            }
        }
        if (!answered) throw java.io.IOException()
        return null
    }

    private fun check(f: Item, a: JSONObject?) {
        val now = System.currentTimeMillis()
        if (a == null) {
            if (f.flying != true || now - f.seen < 25 * 60_000L) return
            if (f.lastKm < 45 && f.lastAlt < 7000) {
                tell(f, word("{0} has probably landed", f.name), word("Last seen low, close to {0}. The signal is often lost near the ground.", f.place))
                f.done = true
            } else if (!f.toldLost) {
                f.toldLost = true
                tell(f, word("No signal from {0} for now", f.name), word("This is normal over sea and remote land. It does not mean that anything is wrong."))
            }
            return
        }
        // The same flight number flies every day: an aircraft far from the departure airport long
        // before the ticket's time is another day's flight.
        if (f.waiting && now < f.dep - 40 * 60_000L && a.optString("alt_baro") != "ground") return
        f.seen = now
        val onGround = a.optString("alt_baro") == "ground"
        val alt = if (onGround) 0.0 else a.optDouble("alt_baro", a.optDouble("alt_geom", 0.0))
        val speed = a.optDouble("gs", 0.0)
        f.lastAlt = alt
        if (!f.lat.isNaN() && !f.lon.isNaN()) {
            f.lastKm = km(a.getDouble("lat"), a.getDouble("lon"), f.lat, f.lon)
            f.minutes = if (onGround || speed < 60) 999
            else (maxOf(0.0, f.lastKm - 200) / (speed * 1.852) * 60 + minOf(f.lastKm, 200.0) / 8 + 3).toInt()
        }
        if (onGround) { f.ground++; f.air = 0 } else { f.air++; f.ground = 0 }
        if (f.flying == null) {
            f.flying = !onGround
            f.ground = 0; f.air = 0
            if (!onGround && f.minutes <= 32) f.told30 = true
            return
        }
        // One wrong signal is not enough: two in a row are.
        if (f.flying == false && f.air >= 2) {
            f.flying = true
            tell(f, word("{0} has taken off", f.name), if (f.place.isEmpty()) "" else word("On the way to {0}", f.place))
        } else if (f.flying == true && f.ground >= 2) {
            f.flying = false
            f.done = true
            val there = f.lastKm.isNaN() || f.lastKm < 15
            tell(f, word("{0} has landed", f.name), if (there) "" else word("Not at {0}: about {1} km from there.", f.place, f.lastKm.toInt().toString()))
        } else if (f.flying == true && !f.told30 && f.minutes in 0..32) {
            f.told30 = true
            tell(f, word("{0} lands in about 30 min", f.name), f.place)
        }
    }

    private fun km(a: Double, b: Double, c: Double, d: Double): Double {
        val r = Math.PI / 180
        val h = sin((c - a) * r / 2).pow(2) + cos(a * r) * cos(c * r) * sin((d - b) * r / 2).pow(2)
        return 12742 * asin(minOf(1.0, sqrt(h)))
    }

    private fun word(key: String, vararg a: String) = Words.get(this, key, *a)

    private fun open(): PendingIntent = PendingIntent.getActivity(
        this, 0, Intent(this, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE
    )

    private fun builder(channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channel)
        else @Suppress("DEPRECATION") Notification.Builder(this)

    private fun show(text: String) {
        val end = PendingIntent.getService(
            this, 1, Intent(this, FlightWatch::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE
        )
        @Suppress("DEPRECATION")
        val n = builder("watching").setSmallIcon(R.drawable.ic_stat_plane)
            .setContentTitle(word("Watching for you")).setContentText(text)
            .setContentIntent(open()).setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .addAction(Notification.Action.Builder(null as android.graphics.drawable.Icon?, word("Stop"), end).build())
            .build()
        if (Build.VERSION.SDK_INT >= 34) startForeground(9, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        else startForeground(9, n)
    }

    private fun tell(f: Item, title: String, body: String) {
        val m = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        m.notify(
            f.key.hashCode(),
            builder("flights").setSmallIcon(R.drawable.ic_stat_plane)
                .setContentTitle(title).setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(open()).setAutoCancel(true)
                // On a locked screen the phone's own rules decide whether names are shown.
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .build()
        )
    }

    companion object {
        const val STOP = "stop"

        fun channels(c: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val m = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            m.createNotificationChannel(
                NotificationChannel("flights", Words.get(c, "Flights you follow"), NotificationManager.IMPORTANCE_DEFAULT)
            )
            m.createNotificationChannel(
                NotificationChannel("flight", Words.get(c, "Your next flight"), NotificationManager.IMPORTANCE_LOW)
            )
            m.createNotificationChannel(
                NotificationChannel("watching", Words.get(c, "Watching in the background"), NotificationManager.IMPORTANCE_LOW)
            )
        }
    }
}
