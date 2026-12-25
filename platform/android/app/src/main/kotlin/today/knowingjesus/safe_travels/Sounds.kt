// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** The sounds of the games. Music of another app, and calls, always come first. */
class Sounds(private val c: Context, m: BinaryMessenger) {
    private val audio = c.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()
    private val ready = HashSet<Int>()
    private val loops = HashMap<String, Int>()
    private val want = HashMap<String, Float>()
    private var mine = false

    /** The last short sounds, to end them when the game is left. */
    private val once = ArrayDeque<Int>()
    private var left = 0L

    /** Asked for while the sounds were still being read. */
    private var soon: Triple<String, Float, Float>? = null
    private var asked = 0L

    /** Android says who may be heard. */
    private val turn = AudioManager.OnAudioFocusChangeListener { f ->
        if (f == AudioManager.AUDIOFOCUS_GAIN) {
            mine = true
            goOn()
        } else {
            // A call, a message read aloud, or music that the person started.
            if (f == AudioManager.AUDIOFOCUS_LOSS) giveBack()
            mine = false
            silence()
        }
    }

    init {
        MethodChannel(m, "safe_travels/sound").setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> {
                    load(call.argument<String>("name")!!, call.argument<ByteArray>("wav")!!)
                    result.success(null)
                }
                "begin" -> result.success(begin())
                "play" -> {
                    play(call.argument<String>("name")!!, call.argument<Double>("volume")!!.toFloat(), call.argument<Double>("pitch")!!.toFloat())
                    result.success(null)
                }
                "loop" -> {
                    loop(call.argument<String>("name")!!, call.argument<Double>("volume")!!.toFloat())
                    result.success(null)
                }
                "stop" -> {
                    stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun load(name: String, wav: ByteArray) {
        val p = pool ?: SoundPool.Builder().setMaxStreams(10).setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        ).build().also {
            pool = it
            it.setOnLoadCompleteListener { _, id, bad ->
                if (bad != 0) return@setOnLoadCompleteListener
                ready.add(id)
                if (ready.size == ids.size) Log.i("safe_travels", "sounds ready: ${ready.size}")
                ids.entries.firstOrNull { e -> e.value == id }?.key?.let { n -> want[n]?.let { v -> loop(n, v) } }
                soon?.let { (n, v, h) ->
                    if (ids[n] == id) {
                        soon = null
                        if (SystemClock.elapsedRealtime() - asked < 1500) play(n, v, h)
                    }
                }
            }
        }
        val f = File(File(c.cacheDir, "sound").apply { mkdirs() }, "$name.wav")
        if (f.length() != wav.size.toLong()) f.writeBytes(wav)
        ids[name] = p.load(f.path, 1)
    }

    /** Asks for the turn; false while something else is playing. */
    @Suppress("DEPRECATION")
    private fun begin(): Boolean {
        if (mine) return true
        // Right after a game its own last sound may still count as music.
        val own = SystemClock.elapsedRealtime() - left < 1500
        if (audio.mode != AudioManager.MODE_NORMAL || audio.isMusicActive && !own) return false
        mine = audio.requestAudioFocus(turn, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        if (mine) goOn()
        return mine
    }

    @Suppress("DEPRECATION")
    private fun giveBack() {
        audio.abandonAudioFocus(turn)
        mine = false
    }

    private fun play(name: String, volume: Float, pitch: Float) {
        val id = ids[name] ?: return
        if (mine && id !in ready) {
            soon = Triple(name, volume, pitch)
            asked = SystemClock.elapsedRealtime()
        }
        if (mine && id in ready) {
            val s = pool!!.play(id, volume, volume, 1, 0, pitch.coerceIn(.5f, 2f))
            Log.d("safe_travels", "sound $name, voice $s")
            once.addLast(s)
            if (once.size > 10) once.removeFirst()
        }
    }

    private fun loop(name: String, volume: Float) {
        want[name] = volume
        val s = loops[name]
        if (s != null) {
            if (volume > 0) {
                pool?.setVolume(s, volume, volume)
            } else {
                pool?.stop(s)
                loops.remove(name)
            }
            return
        }
        val id = ids[name] ?: return
        if (volume <= 0 || !mine || id !in ready) return
        val n = pool!!.play(id, volume, volume, 2, -1, 1f)
        if (n != 0) loops[name] = n
        Log.i("safe_travels", "sound $name goes on, voice $n")
    }

    private fun goOn() {
        for ((n, v) in want.toMap()) if (v > 0) loop(n, v)
    }

    private fun silence() {
        for (s in once) pool?.stop(s)
        once.clear()
        for (s in loops.values) pool?.stop(s)
        loops.clear()
    }

    fun stop() {
        silence()
        want.clear()
        if (mine) left = SystemClock.elapsedRealtime()
        if (mine) giveBack()
    }
}
