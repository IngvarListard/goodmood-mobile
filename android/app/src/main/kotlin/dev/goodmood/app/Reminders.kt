package dev.goodmood.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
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
        val state = load(context)
        return mapOf("available" to available(context), "slots" to (0..3).map { index ->
            val item = slot(state, index)
            val minute = item.optInt("minute", -1)
            mapOf("enabled" to item.optBoolean("enabled", false), "minute" to if (validMinute(minute)) minute else null)
        })
    }

    @Synchronized
    fun write(context: Context, index: Int, enabled: Boolean, minute: Int?) {
        val state = load(context)
        val item = slot(state, index)
        item.put("enabled", enabled)
        if (minute != null) item.put("minute", minute)
        save(context, state)
        if (!enabled) manager(context).cancel(index)
        plan(context, index)
    }

    @Synchronized
    fun setLanguage(context: Context, language: String) {
        val state = load(context)
        state.put("language", language)
        save(context, state)
    }

    private fun alarm(context: Context, index: Int, token: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).setAction(ALARM_ACTION)
            .putExtra("slot", index).putExtra("token", token)
        return PendingIntent.getBroadcast(context, index, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    @Synchronized
    fun replan(context: Context) {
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
            val enabled = item.optBoolean("enabled", false)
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
        if (item.optBoolean("enabled", false) && validMinute(minute)) {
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
        if (!item.optBoolean("enabled", false) || !validMinute(item.optInt("minute", -1)) ||
            token != item.optString("alarmToken", "") || time < 0) return
        val now = System.currentTimeMillis()
        val today = date(now)
        try {
            if (time <= now && date(time) == today && !shown(state, index, today)) {
                if (index == 3 || available(context)) {
                    state.getJSONObject("shown").put("$index:$today", true)
                    save(context, state)
                    if (available(context) && (index != 3 || InsightReminderEligibility.hasMatch(context, today))) {
                        try {
                            show(context, state, index)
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

    private fun show(context: Context, state: JSONObject, index: Int) {
        val intent = Intent(context, MainActivity::class.java).setAction(OPEN_ACTION)
            .putExtra(OPEN_TOKEN, state.getString("openToken"))
            .putExtra("slot", index)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(context, index, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val selected = state.optString("language", "system")
        val language = if (selected == "system") Locale.getDefault().language else selected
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
        if (intent.getIntExtra("slot", -1) == 3) {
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
        } else {
            try {
                Reminders.receive(context, intent)
            } catch (_: Exception) {
                // Leave private state intact; channel calls can report reminder errors.
            }
        }
    }
}

class ReminderRescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            if (Reminders.isSystemAction(intent.action)) Reminders.replan(context)
        } catch (_: Exception) {
            // Leave private state intact; channel calls can report reminder errors.
        }
    }
}
