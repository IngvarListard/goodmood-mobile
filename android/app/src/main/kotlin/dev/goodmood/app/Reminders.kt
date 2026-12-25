package dev.goodmood.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.UUID

internal object Reminders {
    private const val CHANNEL = "diary_reminders"
    private const val ALARM_ACTION = "dev.goodmood.app.REMINDER_ALARM"
    const val OPEN_ACTION = "dev.goodmood.app.REMINDER_OPEN"
    private const val OPEN_TOKEN = "reminder_token"
    private val systemActions = setOf(
        Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
        Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
    )

    private fun file(context: Context) = AtomicFile(File(context.noBackupFilesDir, "reminders.json"))

    private fun insightsEnabled(context: Context): Boolean {
        val file = File(context.getDatabasePath("entries.db").parentFile, "insights_enabled")
        if (!file.exists()) return true
        return try {
            file.readText(Charsets.UTF_8).trim() == "true"
        } catch (_: Exception) {
            false
        }
    }

    private fun load(context: Context): JSONObject {
        val file = file(context)
        val state = if (file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()) JSONObject(String(file.readFully(), Charsets.UTF_8))
        else JSONObject().put("slots", org.json.JSONArray().put(JSONObject()).put(JSONObject()).put(JSONObject()))
            .put("shown", JSONObject()).put("openToken", UUID.randomUUID().toString())
        val slots = state.getJSONArray("slots")
        if (slots.length() == 3) slots.put(JSONObject())
        return state
    }

    private fun save(context: Context, state: JSONObject) {
        val file = file(context)
        val stream = file.startWrite()
        try {
            stream.write(state.toString().toByteArray(Charsets.UTF_8))
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    private fun slot(state: JSONObject, index: Int) = state.getJSONArray("slots").getJSONObject(index)
    private fun validMinute(minute: Int) = minute in 0..1439
    private fun date(time: Long): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(time)
    private fun shown(state: JSONObject, index: Int, day: String) =
        state.getJSONObject("shown").optBoolean("$index:$day", false)

    private data class Configuration(val language: String, val slots: List<Pair<Int?, Boolean>>)

    private fun configuration(context: Context): Configuration {
        val file = context.getDatabasePath("entries.db")
        check(file.exists())
        return SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery(
                "SELECT slot, minute, enabled, language FROM reminder_settings CROSS JOIN preferences ORDER BY slot",
                null,
            ).use { cursor ->
                var language = ""
                val slots = (0..3).map { index ->
                    check(cursor.moveToNext() && cursor.getType(0) == Cursor.FIELD_TYPE_INTEGER && cursor.getLong(0) == index.toLong())
                    check(cursor.isNull(1) || cursor.getType(1) == Cursor.FIELD_TYPE_INTEGER)
                    val minute = if (cursor.isNull(1)) null else cursor.getLong(1).also { check(it in 0..1439) }.toInt()
                    check(cursor.getType(2) == Cursor.FIELD_TYPE_INTEGER)
                    val enabled = cursor.getLong(2)
                    check(enabled in 0..1 && (enabled == 0L || minute != null))
                    check(cursor.getType(3) == Cursor.FIELD_TYPE_STRING)
                    language = cursor.getString(3)
                    check(language in listOf("system", "russian", "english"))
                    minute to (enabled == 1L)
                }
                check(!cursor.moveToNext())
                Configuration(language, slots)
            }
        }
    }

    @Synchronized
    fun readLegacyConfiguration(context: Context): List<Map<String, Any?>> {
        val state = load(context)
        val slots = state.getJSONArray("slots")
        check(slots.length() == 4)
        return (0..3).map { index ->
            val item = slot(state, index)
            val minuteValue = item.opt("minute")
            val enabledValue = item.opt("enabled")
            check(minuteValue == null || minuteValue == JSONObject.NULL ||
                (minuteValue is Int && validMinute(minuteValue)))
            check(enabledValue == null || enabledValue is Boolean)
            val minute = if (minuteValue is Int) minuteValue else null
            val enabled = enabledValue as? Boolean ?: false
            check(!enabled || minute != null)
            mapOf("slot" to index, "minute" to minute, "enabled" to enabled)
        }
    }

    @Synchronized
    fun reconcile(context: Context): Map<String, Any> {
        val config = configuration(context)
        val state = load(context)
        val changed = mutableListOf<Int>()
        for (index in 0..3) {
            val item = slot(state, index)
            val (minute, enabled) = config.slots[index]
            if (item.opt("minute").let { if (it == JSONObject.NULL) null else it } != minute ||
                item.optBoolean("enabled", false) != enabled) {
                item.put("minute", minute ?: JSONObject.NULL).put("enabled", enabled)
                item.remove("alarmToken")
                item.remove("alarmTime")
                changed.add(index)
            }
        }
        if (changed.isNotEmpty()) {
            save(context, state)
            for (index in changed) {
                if (!config.slots[index].second) manager(context).cancel(index)
                plan(context, index)
            }
        }
        ensurePlans(context)
        return snapshot(context)
    }

    private fun manager(context: Context): NotificationManager {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "GoodMood", NotificationManager.IMPORTANCE_DEFAULT))
        }
        return manager
    }

    fun available(context: Context): Boolean {
        val manager = manager(context)
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            (manager.getNotificationChannel(CHANNEL)?.importance?.let { it != NotificationManager.IMPORTANCE_NONE } ?: false)
    }

    @Synchronized
    fun snapshot(context: Context): Map<String, Any> {
        val config = configuration(context)
        return mapOf("available" to available(context), "slots" to config.slots.map { (minute, enabled) ->
            mapOf("enabled" to enabled, "minute" to minute)
        })
    }

    @Synchronized
    fun write(context: Context, index: Int, enabled: Boolean, minute: Int?) {
        configuration(context)
        val dbFile = context.getDatabasePath("entries.db")
        SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
            val values = ContentValues().apply {
                if (minute == null) putNull("minute") else put("minute", minute)
                put("enabled", if (enabled) 1 else 0)
            }
            check(db.update("reminder_settings", values, "slot = ?", arrayOf(index.toString())) == 1)
        }
        reconcile(context)
    }

    private fun alarm(context: Context, index: Int, token: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).setAction(ALARM_ACTION)
            .putExtra("slot", index).putExtra("token", token)
        return PendingIntent.getBroadcast(context, index, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    @Synchronized
    fun replan(context: Context) {
        reconcile(context)
        for (index in 0..3) plan(context, index)
    }

    @Synchronized
    fun ensurePlans(context: Context) {
        val state = load(context)
        val now = System.currentTimeMillis()
        for (index in 0..3) {
            val item = slot(state, index)
            val intent = Intent(context, ReminderReceiver::class.java).setAction(ALARM_ACTION)
            val pending = PendingIntent.getBroadcast(
                context, index, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            val enabled = item.optBoolean("enabled", false) &&
                (index != 3 || insightsEnabled(context))
            if (!enabled) manager(context).cancel(index)
            val time = item.optLong("alarmTime", -1)
            val valid = enabled && validMinute(item.optInt("minute", -1)) &&
                item.optString("alarmToken", "").isNotEmpty() && time > 0 &&
                (time > now || date(time) == date(now))
            if ((enabled && (!valid || pending == null)) || (!enabled && pending != null)) plan(context, index)
        }
    }

    private fun plan(context: Context, index: Int) {
        val state = load(context)
        val item = slot(state, index)
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = alarm(context, index, "")
        alarms.cancel(pending)
        pending.cancel()
        item.remove("alarmToken")
        item.remove("alarmTime")
        val minute = item.optInt("minute", -1)
        val enabled = item.optBoolean("enabled", false) &&
            (index != 3 || insightsEnabled(context))
        if (enabled && validMinute(minute)) {
            val now = System.currentTimeMillis()
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, minute / 60)
                set(Calendar.MINUTE, minute % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            while (next.timeInMillis <= now || shown(state, index, date(next.timeInMillis))) {
                next.add(Calendar.DAY_OF_MONTH, 1)
                next.set(Calendar.HOUR_OF_DAY, minute / 60)
                next.set(Calendar.MINUTE, minute % 60)
            }
            val token = UUID.randomUUID().toString()
            item.put("alarmToken", token).put("alarmTime", next.timeInMillis)
            save(context, state)
            alarms.set(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm(context, index, token))
        } else {
            if (index == 3) manager(context).cancel(index)
            save(context, state)
        }
    }

    @Synchronized
    fun receive(context: Context, intent: Intent) {
        if (intent.action != ALARM_ACTION) return
        val index = intent.getIntExtra("slot", -1)
        val token = intent.getStringExtra("token") ?: return
        if (index !in 0..3 || token.isEmpty()) return
        val state = load(context)
        val item = slot(state, index)
        val time = item.optLong("alarmTime", -1)
        if (time < 0 || token != item.optString("alarmToken", "")) return
        val config = try {
            configuration(context)
        } catch (_: Exception) {
            // A temporarily unavailable database must not lose the next alarm.
            try { plan(context, index) } catch (_: Exception) { }
            return
        }
        val (minute, enabled) = config.slots[index]
        if (!enabled || item.opt("minute") != minute || !item.optBoolean("enabled", false)) return
        if (index == 3 && !insightsEnabled(context)) {
            plan(context, index)
            return
        }
        val now = System.currentTimeMillis()
        val today = date(now)
        try {
            if (time <= now && date(time) == today && !shown(state, index, today)) {
                if (index == 3 || available(context)) {
                    state.getJSONObject("shown").put("$index:$today", true)
                    save(context, state)
                    if (available(context) && (index != 3 ||
                            (insightsEnabled(context) &&
                                InsightReminderEligibility.hasMatch(context, today, now) &&
                                insightsEnabled(context)))) {
                        try {
                            show(context, state, index, config.language)
                        } catch (_: SecurityException) {
                            // Permission can be revoked between the availability check and notify.
                        }
                    }
                }
            }
        } finally {
            plan(context, index)
        }
    }

    private fun show(context: Context, state: JSONObject, index: Int, selected: String) {
        val intent = Intent(context, MainActivity::class.java).setAction(OPEN_ACTION)
            .putExtra(OPEN_TOKEN, state.getString("openToken"))
            .putExtra("slot", index)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(context, index, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val language = when (selected) {
            "system" -> Locale.getDefault().language
            "russian" -> "ru"
            else -> "en"
        }
        val localized = context.createConfigurationContext(android.content.res.Configuration(context.resources.configuration).apply {
            setLocale(Locale(if (language == "ru") "ru" else "en"))
        })
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        val notification = builder.setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("GoodMood").setContentText(localized.getString(if (index == 3) R.string.insight_reminder_message else R.string.reminder_message))
            .setContentIntent(tap).setAutoCancel(true).build()
        manager(context).notify(index, notification)
    }

    @Synchronized
    fun acceptOpen(context: Context, intent: Intent?): Boolean {
        if (intent?.action != OPEN_ACTION) return false
        val state = load(context)
        val route = try {
            val token = intent.getStringExtra(OPEN_TOKEN)
            val index = if (intent.hasExtra("slot")) intent.getIntExtra("slot", -1) else 0
            intent.removeExtra(OPEN_TOKEN)
            intent.removeExtra("slot")
            if (token != state.getString("openToken")) null
            else when (index) {
                in 0..2 -> "diary"
                3 -> "insight"
                else -> null
            }
        } catch (_: RuntimeException) {
            null
        }
        intent.action = null
        if (route != null) {
            state.put("pendingOpen", route)
            save(context, state)
        }
        return route != null
    }

    @Synchronized
    fun takeLaunch(context: Context): String? {
        val state = load(context)
        val pending = state.opt("pendingOpen")
        val route = when (pending) {
            true -> "diary"
            "diary", "insight" -> pending as String
            else -> null
        }
        if (pending != null) {
            state.remove("pendingOpen")
            save(context, state)
        }
        return route
    }

    fun isSystemAction(action: String?) = action != null && action in systemActions
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Thread {
            try {
                Reminders.receive(context.applicationContext, intent)
            } catch (_: Exception) {
                // Leave private state intact; channel calls can report reminder errors.
            } finally {
                pending.finish()
            }
        }.start()
    }
}

class ReminderRescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!Reminders.isSystemAction(intent.action)) return
        val pending = goAsync()
        Thread {
            try {
                Reminders.replan(context.applicationContext)
            } catch (_: Exception) {
                // Leave private state intact; channel calls can report reminder errors.
            } finally {
                pending.finish()
            }
        }.start()
    }
}
