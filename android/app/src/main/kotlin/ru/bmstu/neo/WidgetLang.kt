package ru.bmstu.neo

import android.content.Context
import android.os.LocaleList
import org.json.JSONObject

/**
 * Language of the widget and the Live Update notification: the app's interface language.
 * The schedule payload carries it ("lang"); before the first sync it is read from the
 * app's saved choice, and for "System" (or nothing saved) from the phone.
 */
object WidgetLang {
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val KEY_LANGUAGE = "flutter.bmstu_pref_language_v1"

    // Same rule as the app's "System" language
    private val russianFirst = setOf("ru", "be", "uk", "kk", "ky", "uz", "tg", "hy", "az", "tt", "ba")

    fun isEnglish(context: Context, json: JSONObject?): Boolean {
        val lang = json?.optString("lang", "") ?: ""
        if (lang.isNotEmpty()) return lang == "en"
        val saved = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).getString(KEY_LANGUAGE, null)
        return when (saved) {
            "en" -> true
            "ru" -> false
            else -> systemPrefersEnglish()
        }
    }

    private fun systemPrefersEnglish(): Boolean {
        val locales = LocaleList.getDefault()
        for (i in 0 until locales.size()) {
            val code = locales[i].language
            if (code in russianFirst) return false
            if (code == "en") return true
        }
        return locales.size() > 0
    }
}
