// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

package today.knowingjesus.safe_travels

import android.content.Context
import org.json.JSONObject

/** The sentences of the notifications in the language of the app. Without them, English. */
object Words {
    private const val FILE = "words"

    fun keep(c: Context, json: String) {
        c.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putString(FILE, json).apply()
    }

    fun get(c: Context, key: String, vararg a: String): String {
        val s = try {
            JSONObject(c.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(FILE, "{}")!!).optString(key, key)
        } catch (e: Exception) {
            key
        }
        return Regex("\\{(\\d)\\}").replace(s) { m -> a.getOrElse(m.groupValues[1].toInt()) { "" } }
    }
}
