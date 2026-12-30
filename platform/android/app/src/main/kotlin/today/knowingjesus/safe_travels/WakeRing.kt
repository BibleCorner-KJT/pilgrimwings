// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import org.json.JSONObject

/**
 * "Wake me before landing": trembles, and rings when that was chosen, until somebody taps Stop or ten more
 * minutes, for two minutes at most. It needs no internet and nothing is noted anywhere.
 */
class WakeRing : Service() {
    private var player: MediaPlayer? = null
    private var lock: PowerManager.WakeLock? = null
    private val hand = Handler(Looper.getMainLooper())

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        val said = i?.getStringExtra("wake")
        if (said == null || i.action == STOP || i.action == LATER) {
            if (i?.action == LATER && said != null) plan(this, System.currentTimeMillis() + 10 * 60_000L, said, AGAIN)
            end()
            return START_NOT_STICKY
        }
        val j = JSONObject(said)
        val n = note(said, j)
        if (Build.VERSION.SDK_INT >= 34) startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        else startForeground(ID, n)
        lock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SafeTravels:wake").also { it.acquire(LONGEST + 5000) }
        tremble()
        if (j.optBoolean("sound")) ring()
        hand.removeCallbacksAndMessages(null)
        hand.postDelayed({
            quiet()
            // The words stay for whoever looks later.
            if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_DETACH) else @Suppress("DEPRECATION") stopForeground(false)
            stopSelf()
        }, LONGEST)
        return START_NOT_STICKY
    }

    private fun note(said: String, j: JSONObject): Notification {
        if (Build.VERSION.SDK_INT >= 26) {
            // The trembling is done here, so that it also works on a silent phone.
            val c = NotificationChannel("wake", Words.get(this, "Wake me before landing"), NotificationManager.IMPORTANCE_HIGH)
            c.setSound(null, null)
            c.enableVibration(false)
            c.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(c)
        }
        fun tap(what: String, n: Int) = PendingIntent.getService(
            this, n, Intent(this, WakeRing::class.java).setAction(what).putExtra("wake", said),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        fun button(word: String, p: PendingIntent) =
            Notification.Action.Builder(null as android.graphics.drawable.Icon?, Words.get(this, word), p).build()
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "wake") else Notification.Builder(this).setPriority(Notification.PRIORITY_MAX)
        return b.setSmallIcon(R.drawable.ic_stat_plane)
            .setContentTitle(j.getString("title")).setContentText(j.optString("body"))
            .setStyle(Notification.BigTextStyle().bigText(j.optString("body")))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(
                PendingIntent.getActivity(
                    this, 0, Intent(this, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    PendingIntent.FLAG_IMMUTABLE
                )
            )
            .setDeleteIntent(tap(STOP, 1))
            .addAction(button("Stop", tap(STOP, 1)))
            .addAction(button("10 more minutes", tap(LATER, 2)))
            .build()
    }

    @Suppress("DEPRECATION")
    private fun shaker(): Vibrator =
        if (Build.VERSION.SDK_INT >= 31) (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        else getSystemService(Context.VIBRATOR_SERVICE) as Vibrator

    private fun tremble() {
        val times = longArrayOf(0, 700, 400, 700, 1200)
        val alarm = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
        try {
            when {
                Build.VERSION.SDK_INT >= 33 -> shaker().vibrate(
                    VibrationEffect.createWaveform(times, 0), VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM)
                )
                Build.VERSION.SDK_INT >= 26 -> @Suppress("DEPRECATION") shaker().vibrate(VibrationEffect.createWaveform(times, 0), alarm)
                else -> @Suppress("DEPRECATION") shaker().vibrate(times, 0, alarm)
            }
        } catch (_: Exception) {
            // A tablet without a motor still shows the words.
        }
    }

    /** With headphones on, only they are used, so that the others sleep on. */
    private fun ring() {
        val ears = (getSystemService(Context.AUDIO_SERVICE) as AudioManager).getDevices(AudioManager.GET_DEVICES_OUTPUTS).any {
            it.type in setOf(
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, 22 /* USB headset */, 26 /* Bluetooth LE headset */
            )
        }
        val from = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION) ?: return
        try {
            player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(if (ears) AudioAttributes.USAGE_MEDIA else AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
                )
                setDataSource(this@WakeRing, from)
                isLooping = true
                setVolume(.4f, .4f)
                prepare()
                start()
            }
            hand.postDelayed({ player?.setVolume(1f, 1f) }, 12_000)
        } catch (_: Exception) {
            // Without a sound it still trembles.
        }
    }

    private fun quiet() {
        try {
            shaker().cancel()
            player?.stop()
        } catch (_: Exception) {
        }
        player?.release()
        player = null
        if (lock?.isHeld == true) lock?.release()
        lock = null
    }

    private fun end() {
        hand.removeCallbacksAndMessages(null)
        quiet()
        @Suppress("DEPRECATION")
        stopForeground(true)
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ID)
        stopSelf()
    }

    override fun onDestroy() {
        hand.removeCallbacksAndMessages(null)
        quiet()
        super.onDestroy()
    }

    companion object {
        private const val ID = 11
        private const val STOP = "stop"
        private const val LATER = "later"
        private const val AGAIN = 90
        private const val LONGEST = 120_000L

        /** Like the alarm clock of the phone: it also comes while the phone sleeps deeply. */
        fun plan(c: Context, at: Long, said: String, code: Int) {
            val m = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val p = PendingIntent.getBroadcast(
                c, code, Intent(c, Wake::class.java).putExtra("wake", said),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val open = PendingIntent.getActivity(
                c, 0, Intent(c, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE
            )
            if (Build.VERSION.SDK_INT < 31 || m.canScheduleExactAlarms()) m.setAlarmClock(AlarmManager.AlarmClockInfo(at, open), p)
            else m.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p)
        }

        fun start(c: Context, said: String) {
            val s = Intent(c, WakeRing::class.java).putExtra("wake", said)
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(s) else c.startService(s)
            } catch (_: Exception) {
                val j = JSONObject(said)
                Wake.say(c, j.getString("title"), j.optString("body"))
            }
        }
    }
}
