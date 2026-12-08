package ru.bmstu.neo

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

class ScheduleWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH_WIDGET) {
            updateAllWidgets(context)
        }
    }

    companion object {
        const val PREFS_NAME = "bmstu_widget_prefs"
        const val KEY_SCHEDULE_JSON = "widget_schedule_data"
        const val ACTION_REFRESH_WIDGET = "ru.bmstu.neo.REFRESH_WIDGET"

        // Snapshot stored by the Dart background sync (silent push / periodic check). It runs
        // in its own Flutter engine without MainActivity's channel, so it writes here instead.
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val KEY_BACKGROUND_JSON = "flutter.widget_schedule_json_v1"

        /** The newer of the snapshot the open app sent and the one a background sync stored. */
        fun latestScheduleJson(context: Context): String? {
            val sent = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(KEY_SCHEDULE_JSON, null)
            val background = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE).getString(KEY_BACKGROUND_JSON, null)
            return listOfNotNull(sent, background).maxByOrNull { generatedAt(it) }
        }

        private fun generatedAt(json: String): Long =
            try { JSONObject(json).optLong("generatedAt", 0L) } catch (e: Exception) { -1L }

        fun updateAllWidgets(context: Context) {
            try {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val componentName = ComponentName(context, ScheduleWidgetProvider::class.java)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)

                for (appWidgetId in appWidgetIds) {
                    updateAppWidget(context, appWidgetManager, appWidgetId)
                }
            } catch (e: Exception) {
                // Ignore
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.schedule_widget)
            val rawJson = latestScheduleJson(context)

            // Setup PendingIntent to launch app when clicking anywhere on the widget
            val appIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                appIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            views.setOnClickPendingIntent(R.id.widget_empty_view, pendingIntent)
            views.setOnClickPendingIntent(R.id.widget_lessons_container, pendingIntent)

            if (rawJson != null) {
                try {
                    val json = JSONObject(rawJson)
                    val en = WidgetLang.isEnglish(context, json)
                    val groupTitle = json.optString("groupTitle", if (en) "BMSTU" else "МГТУ")
                    val dayTitle = json.optString("dayTitle", if (en) "Schedule" else "Расписание")
                    val weekParity = json.optString("weekParity", "")
                    val lessons = json.optJSONArray("lessons") ?: JSONArray()
                    val hasLessons = lessons.length() > 0

                    views.setTextViewText(R.id.widget_group_title, groupTitle)
                    views.setTextViewText(R.id.widget_day_title, dayTitle)
                    views.setTextViewText(R.id.widget_week_parity, weekParity)
                    bindLiveStatus(views, json, en)

                    if (!hasLessons) {
                        val isTomorrow = json.optBoolean("isTomorrow", false)
                        val emptyMsg = when {
                            isTomorrow && en -> "No classes tomorrow! Rest up ✨"
                            isTomorrow -> "На завтра пар нет! Отдыхайте ✨"
                            en -> "No classes today! Rest up 🎉"
                            else -> "На сегодня пар нет! Отдыхайте 🎉"
                        }
                        views.setTextViewText(R.id.widget_empty_text, emptyMsg)
                        views.setViewVisibility(R.id.widget_empty_view, View.VISIBLE)
                        views.setViewVisibility(R.id.widget_lessons_container, View.GONE)
                    } else {
                        views.setViewVisibility(R.id.widget_empty_view, View.GONE)
                        views.setViewVisibility(R.id.widget_lessons_container, View.VISIBLE)

                        // Bind rows 1 to 4
                        bindLessonRow(
                            views,
                            rowLayoutId = R.id.row_1,
                            numId = R.id.row_1_num,
                            timeId = R.id.row_1_time,
                            typeId = R.id.row_1_type,
                            roomId = R.id.row_1_room,
                            titleId = R.id.row_1_title,
                            lesson = if (lessons.length() > 0) lessons.optJSONObject(0) else null,
                            pairIndex = 0,
                            en = en
                        )

                        bindLessonRow(
                            views,
                            rowLayoutId = R.id.row_2,
                            numId = R.id.row_2_num,
                            timeId = R.id.row_2_time,
                            typeId = R.id.row_2_type,
                            roomId = R.id.row_2_room,
                            titleId = R.id.row_2_title,
                            lesson = if (lessons.length() > 1) lessons.optJSONObject(1) else null,
                            pairIndex = 1,
                            en = en
                        )

                        bindLessonRow(
                            views,
                            rowLayoutId = R.id.row_3,
                            numId = R.id.row_3_num,
                            timeId = R.id.row_3_time,
                            typeId = R.id.row_3_type,
                            roomId = R.id.row_3_room,
                            titleId = R.id.row_3_title,
                            lesson = if (lessons.length() > 2) lessons.optJSONObject(2) else null,
                            pairIndex = 2,
                            en = en
                        )

                        bindLessonRow(
                            views,
                            rowLayoutId = R.id.row_4,
                            numId = R.id.row_4_num,
                            timeId = R.id.row_4_time,
                            typeId = R.id.row_4_type,
                            roomId = R.id.row_4_room,
                            titleId = R.id.row_4_title,
                            lesson = if (lessons.length() > 3) lessons.optJSONObject(3) else null,
                            pairIndex = 3,
                            en = en
                        )

                        // More indicator
                        if (lessons.length() > 4) {
                            val moreCount = lessons.length() - 4
                            views.setTextViewText(R.id.widget_row_more, if (en) "+ $moreCount more in the app →" else "+ ещё $moreCount ${russianPairs(moreCount)} в приложении →")
                            views.setViewVisibility(R.id.widget_row_more, View.VISIBLE)
                        } else {
                            views.setViewVisibility(R.id.widget_row_more, View.GONE)
                        }

                        // Schedule exact AlarmManager updates when pair starts or ends
                        scheduleNextRefresh(context, json)
                    }
                } catch (e: Exception) {
                    val en = WidgetLang.isEnglish(context, null)
                    views.setTextViewText(R.id.widget_status_headline, if (en) "Tap to open" else "Нажмите, чтобы открыть")
                    views.setViewVisibility(R.id.widget_status_headline, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_live_status_container, View.GONE)
                    views.setViewVisibility(R.id.widget_empty_view, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_lessons_container, View.GONE)
                }
            } else {
                // Fallback default state before first app sync
                val en = WidgetLang.isEnglish(context, null)
                views.setTextViewText(R.id.widget_group_title, if (en) "BMSTU" else "МГТУ")
                views.setTextViewText(R.id.widget_day_title, if (en) "Class schedule" else "Расписание пар")
                views.setTextViewText(R.id.widget_week_parity, "")
                views.setTextViewText(R.id.widget_status_headline, if (en) "Tap to open the app" else "Нажмите для перехода в приложение")
                views.setViewVisibility(R.id.widget_status_headline, View.VISIBLE)
                views.setViewVisibility(R.id.widget_live_status_container, View.GONE)
                views.setTextViewText(R.id.widget_empty_text, if (en) "Tap to open your schedule" else "Нажмите, чтобы открыть расписание")
                views.setViewVisibility(R.id.widget_empty_view, View.VISIBLE)
                views.setViewVisibility(R.id.widget_lessons_container, View.GONE)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun parseTimeToMinutes(timeStr: String): Int? {
            val parts = timeStr.trim().split(":")
            if (parts.size >= 2) {
                val h = parts[0].toIntOrNull()
                val m = parts[1].toIntOrNull()
                if (h != null && m != null) {
                    return h * 60 + m
                }
            }
            return null
        }

        /** 1 пара, 2 пары, 5 пар */
        private fun russianPairs(n: Int): String {
            val mod10 = n % 10
            val mod100 = n % 100
            return when {
                mod10 == 1 && mod100 != 11 -> "пара"
                mod10 in 2..4 && mod100 !in 12..14 -> "пары"
                else -> "пар"
            }
        }

        private fun bindLiveStatus(views: RemoteViews, json: JSONObject, en: Boolean) {
            val lessons = json.optJSONArray("lessons") ?: JSONArray()
            val isTomorrow = json.optBoolean("isTomorrow", false)

            if (isTomorrow || lessons.length() == 0) {
                val msg = if (isTomorrow) {
                    val firstLesson = if (lessons.length() > 0) lessons.optJSONObject(0) else null
                    val startTime = firstLesson?.optString("startTime", "") ?: ""
                    val firstTitle = firstLesson?.optString("disciplineTitle", "") ?: ""
                    when {
                        startTime.isNotEmpty() && en -> "Tomorrow: first class at $startTime • $firstTitle"
                        startTime.isNotEmpty() -> "Завтра: 1 пара в $startTime • $firstTitle"
                        en -> "Tomorrow's schedule"
                        else -> "Расписание на завтра"
                    }
                } else {
                    if (en) "No classes today! Rest up 🎉" else "На сегодня пар нет! Отдыхайте 🎉"
                }
                views.setTextViewText(R.id.widget_status_headline, msg)
                views.setViewVisibility(R.id.widget_status_headline, View.VISIBLE)
                views.setViewVisibility(R.id.widget_live_status_container, View.GONE)
                return
            }

            val cal = MoscowTime.calendar()
            val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

            var currentLesson: JSONObject? = null
            var nextLesson: JSONObject? = null
            var firstStartMin: Int? = null

            for (i in 0 until lessons.length()) {
                val l = lessons.optJSONObject(i) ?: continue
                val startTime = l.optString("startTime", "")
                val endTime = l.optString("endTime", "")
                val sMin = parseTimeToMinutes(startTime)
                val eMin = parseTimeToMinutes(endTime)

                if (sMin != null && (firstStartMin == null || sMin < firstStartMin)) {
                    firstStartMin = sMin
                }

                if (sMin != null && eMin != null) {
                    if (currentMinutes in sMin..eMin) {
                        currentLesson = l
                        break
                    } else if (currentMinutes < sMin && nextLesson == null) {
                        nextLesson = l
                    }
                }
            }

            if (currentLesson != null) {
                val title = currentLesson.optString("disciplineTitle", "")
                val room = currentLesson.optString("room", "")
                val endTime = currentLesson.optString("endTime", "")
                val endMin = parseTimeToMinutes(endTime) ?: 0
                val targetMs = getTargetMillis(endMin)

                val remainingMs = targetMs - System.currentTimeMillis()
                if (remainingMs > 0) {
                    val baseElapsed = android.os.SystemClock.elapsedRealtime() + remainingMs
                    views.setTextViewText(R.id.widget_status_label, if (en) "In class" else "Идёт пара")
                    views.setChronometer(R.id.widget_chronometer, baseElapsed, null, true)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        views.setChronometerCountDown(R.id.widget_chronometer, true)
                    }
                    val roomPart = if (room.isNotEmpty() && room != "—") " ($room)" else ""
                    views.setTextViewText(R.id.widget_status_details, "• $title$roomPart")
                    views.setViewVisibility(R.id.widget_live_status_container, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_status_headline, View.GONE)
                    return
                }
            } else if (nextLesson != null) {
                val title = nextLesson.optString("disciplineTitle", "")
                val room = nextLesson.optString("room", "")
                val startTime = nextLesson.optString("startTime", "")
                val startMin = parseTimeToMinutes(startTime) ?: 0
                val targetMs = getTargetMillis(startMin)

                val isBreak = firstStartMin != null && currentMinutes >= firstStartMin
                val label = when {
                    en -> if (isBreak) "Break" else "Starts in"
                    else -> if (isBreak) "Перемена" else "До начала"
                }

                val remainingMs = targetMs - System.currentTimeMillis()
                if (remainingMs > 0) {
                    val baseElapsed = android.os.SystemClock.elapsedRealtime() + remainingMs
                    views.setTextViewText(R.id.widget_status_label, label)
                    views.setChronometer(R.id.widget_chronometer, baseElapsed, null, true)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        views.setChronometerCountDown(R.id.widget_chronometer, true)
                    }
                    val roomPart = if (room.isNotEmpty() && room != "—") " ($room)" else ""
                    views.setTextViewText(R.id.widget_status_details, "• $title$roomPart")
                    views.setViewVisibility(R.id.widget_live_status_container, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_status_headline, View.GONE)
                    return
                }
            }

            // Default / Finished state
            views.setTextViewText(R.id.widget_status_headline, if (en) "All classes are over for today 🎉" else "Все пары на сегодня завершены 🎉")
            views.setViewVisibility(R.id.widget_status_headline, View.VISIBLE)
            views.setViewVisibility(R.id.widget_live_status_container, View.GONE)
        }

        private fun getTargetMillis(minutes: Int): Long {
            val cal = MoscowTime.calendar()
            cal.set(Calendar.HOUR_OF_DAY, minutes / 60)
            cal.set(Calendar.MINUTE, minutes % 60)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            return cal.timeInMillis
        }

        private fun scheduleNextRefresh(context: Context, json: JSONObject) {
            try {
                val lessons = json.optJSONArray("lessons") ?: return
                val isTomorrow = json.optBoolean("isTomorrow", false)
                if (isTomorrow) return

                val cal = MoscowTime.calendar()
                val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

                var nextBoundaryMin: Int? = null
                for (i in 0 until lessons.length()) {
                    val l = lessons.optJSONObject(i) ?: continue
                    val startMin = parseTimeToMinutes(l.optString("startTime", ""))
                    val endMin = parseTimeToMinutes(l.optString("endTime", ""))

                    if (startMin != null && startMin > currentMinutes) {
                        if (nextBoundaryMin == null || startMin < nextBoundaryMin) {
                            nextBoundaryMin = startMin
                        }
                    }
                    if (endMin != null && endMin > currentMinutes) {
                        if (nextBoundaryMin == null || endMin < nextBoundaryMin) {
                            nextBoundaryMin = endMin
                        }
                    }
                }

                if (nextBoundaryMin != null) {
                    val targetCal = MoscowTime.calendar().apply {
                        set(Calendar.HOUR_OF_DAY, nextBoundaryMin / 60)
                        set(Calendar.MINUTE, nextBoundaryMin % 60)
                        set(Calendar.SECOND, 2)
                        set(Calendar.MILLISECOND, 0)
                    }

                    val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    val intent = Intent(context, ScheduleWidgetProvider::class.java).apply {
                        action = ACTION_REFRESH_WIDGET
                    }
                    val pendingIntent = PendingIntent.getBroadcast(
                        context,
                        1001,
                        intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )

                    if (alarmManager != null) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
                        } else {
                            alarmManager.setExact(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        private fun bindLessonRow(
            views: RemoteViews,
            rowLayoutId: Int,
            numId: Int,
            timeId: Int,
            typeId: Int,
            roomId: Int,
            titleId: Int,
            lesson: JSONObject?,
            pairIndex: Int,
            en: Boolean
        ) {
            if (lesson != null) {
                views.setViewVisibility(rowLayoutId, View.VISIBLE)
                views.setTextViewText(numId, (pairIndex + 1).toString())
                views.setTextViewText(timeId, lesson.optString("time", ""))

                val type = lesson.optString("type", "")
                if (type.isNotEmpty()) {
                    views.setTextViewText(typeId, type)
                    views.setViewVisibility(typeId, View.VISIBLE)
                } else {
                    views.setViewVisibility(typeId, View.GONE)
                }

                val room = lesson.optString("room", "")
                views.setTextViewText(roomId, when {
                    room.isEmpty() -> ""
                    en -> "room $room"
                    else -> "ауд. $room"
                })
                views.setTextViewText(titleId, lesson.optString("disciplineTitle", ""))
            } else {
                views.setViewVisibility(rowLayoutId, View.GONE)
            }
        }
    }
}
