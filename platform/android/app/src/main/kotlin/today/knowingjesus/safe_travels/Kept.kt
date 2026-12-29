// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.content.BroadcastReceiver
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** The key made inside the phone's keystore; it can be used but never read out. */
object DeviceKey {
    private const val ALIAS = "safe_travels_device_key"

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        g.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return g.generateKey()
    }

    fun lock(b: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        return c.iv + c.doFinal(b)
    }

    fun open(b: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, b, 0, 12))
        return c.doFinal(b, 12, b.size - 12)
    }
}

/**
 * What has to come back after the phone restarts: the moments to remind at ("plan") and the flights
 * being watched ("watch"). Written locked with the phone's own key, and deleted when not needed.
 */
object Kept {
    private fun file(c: Context, name: String) = File(c.noBackupFilesDir, "$name.kept")

    fun save(c: Context, name: String, items: String, backup: Boolean) {
        try {
            if (items == "[]") return clear(c, name)
            val j = JSONObject().put("items", JSONArray(items)).put("backup", backup)
                .put("at", System.currentTimeMillis())
            file(c, name).writeBytes(DeviceKey.lock(j.toString().toByteArray()))
        } catch (_: Exception) {
            // Without this copy the alerts still work until the phone restarts.
        }
    }

    fun read(c: Context, name: String): JSONObject? = try {
        val f = file(c, name)
        if (f.exists()) JSONObject(String(DeviceKey.open(f.readBytes()))) else null
    } catch (_: Exception) {
        null
    }

    fun clear(c: Context, name: String) {
        file(c, name).delete()
    }
}

/** Brings the reminders and the watching back after a restart of the phone or an update of the app. */
class Boot : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action != Intent.ACTION_BOOT_COMPLETED && i.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val now = System.currentTimeMillis()
        val watch = JSONArray()
        var backup = true
        Kept.read(c, "watch")?.let { j ->
            backup = j.optBoolean("backup", true)
            val l = j.getJSONArray("items")
            if (now - j.optLong("at") < 30 * 3600_000L) for (n in 0 until l.length()) watch.put(l.getJSONObject(n))
        }
        Kept.read(c, "plan")?.let { j ->
            backup = j.optBoolean("backup", true)
            val l = j.getJSONArray("items")
            val later = JSONArray()
            for (n in 0 until l.length()) {
                val x = l.getJSONObject(n)
                val late = now - x.getLong("at")
                val item = x.optJSONObject("item")
                when {
                    late < 0 || x.optJSONObject("card")?.let { it.getLong("until") > now } == true -> later.put(x)
                    // Missed while the phone was off, but still useful.
                    item != null && late < 20 * 3600_000L -> watch.put(item)
                    x.has("title") && late < 10 * 3600_000L ->
                        Wake.say(c, x.getString("title"), x.optString("body"))
                }
            }
            Wake.plan(c, later.toString(), backup)
        }
        if (watch.length() == 0) return
        val s = Intent(c, FlightWatch::class.java).putExtra("items", watch.toString()).putExtra("backup", backup)
        try {
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(s) else c.startService(s)
        } catch (_: Exception) {
            Wake.say(c, Words.get(c, "Your flight is today"), Words.get(c, "Open PilgrimWings to follow it."))
        }
    }
}

/**
 * Two files that other apps may touch, and only when PilgrimWings hands them the link: the photo the
 * camera app writes, and the picture the person shares.
 */
class Shelf : ContentProvider() {
    companion object {
        const val PHOTO = "pass.jpg"
        const val PICTURE = "travel-story.png"
        fun file(c: Context, name: String) = File(File(c.cacheDir, "shelf").apply { mkdirs() }, name)
        fun link(c: Context, name: String): Uri = Uri.parse("content://${c.packageName}.shelf/$name")
    }

    private fun find(u: Uri): File {
        val n = u.lastPathSegment
        if (n != PHOTO && n != PICTURE) throw FileNotFoundException()
        return file(context!!, n)
    }

    override fun onCreate() = true
    override fun openFile(u: Uri, mode: String): ParcelFileDescriptor =
        ParcelFileDescriptor.open(find(u), ParcelFileDescriptor.parseMode(mode))

    override fun getType(u: Uri) = if (u.lastPathSegment == PHOTO) "image/jpeg" else "image/png"
    override fun query(u: Uri, p: Array<out String>?, s: String?, a: Array<out String>?, o: String?): Cursor {
        val f = find(u)
        return MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)).apply {
            addRow(arrayOf<Any>(f.name, f.length()))
        }
    }

    override fun insert(u: Uri, v: ContentValues?): Uri? = null
    override fun delete(u: Uri, s: String?, a: Array<out String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<out String>?) = 0
}
