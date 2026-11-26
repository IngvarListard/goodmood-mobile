package dev.goodmood.app

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingPermission: Triple<Int, Int, MethodChannel.Result>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        try {
            Reminders.acceptOpen(this, intent)
        } catch (_: Exception) {
            // Keep the diary usable; channel calls can report reminder errors.
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.goodmood.app/reminders").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "read", "takeLaunch" -> {
                            if (call.arguments != null) {
                                result.error("invalid_arguments", "Unexpected arguments", null)
                            } else if (call.method == "read") {
                                result.success(Reminders.snapshot(this))
                            } else {
                                result.success(Reminders.takeLaunch(this))
                            }
                        }
                        "setLanguage" -> {
                            val args = call.arguments as? Map<*, *>
                            val language = args?.get("language")
                            if (args?.keys != setOf("language") || language !is String || language !in listOf("ru", "en", "system")) {
                                result.error("invalid_arguments", "Invalid language", null)
                            } else {
                                Reminders.setLanguage(this, language)
                                result.success(null)
                            }
                        }
                        "write" -> {
                            val args = call.arguments as? Map<*, *>
                            val slot = args?.get("slot")
                            val enabled = args?.get("enabled")
                            val minute = args?.get("minute")
                            if (args?.keys != setOf("slot", "enabled", "minute") ||
                                slot !is Int || slot !in 0..3 || enabled !is Boolean ||
                                (minute != null && (minute !is Int || minute !in 0..1439)) ||
                                (enabled && minute == null)) {
                                result.error("invalid_arguments", "Invalid reminder settings", null)
                            } else {
                                writeReminder(slot, enabled, minute as Int?, result)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("reminder_error", "Unable to access reminders", null)
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        try {
            Reminders.ensurePlans(this)
        } catch (_: Exception) {
            // Keep the diary usable; channel calls can report reminder errors.
        }
    }

    private fun writeReminder(slot: Int, enabled: Boolean, minute: Int?, result: MethodChannel.Result) {
        val snapshot = Reminders.snapshot(this)
        @Suppress("UNCHECKED_CAST")
        val slots = snapshot["slots"] as List<Map<String, Any?>>
        val newlyEnabled = enabled && slots[slot]["enabled"] == false
        if (newlyEnabled && Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            if (pendingPermission != null) {
                result.error("permission_pending", "Notification permission is already being requested", null)
                return
            }
            pendingPermission = Triple(slot, minute!!, result)
            try {
                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 341)
            } catch (error: Exception) {
                pendingPermission = null
                throw error
            }
            return
        }
        if (!newlyEnabled || snapshot["available"] == true) Reminders.write(this, slot, enabled, minute)
        result.success(Reminders.snapshot(this))
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 341) return
        val pending = pendingPermission ?: return
        pendingPermission = null
        try {
            if (permissions.size == 1 && permissions[0] == android.Manifest.permission.POST_NOTIFICATIONS &&
                grantResults.size == 1 && grantResults[0] == PackageManager.PERMISSION_GRANTED && Reminders.available(this)) {
                Reminders.write(this, pending.first, true, pending.second)
            }
            pending.third.success(Reminders.snapshot(this))
        } catch (error: Exception) {
            pending.third.error("reminder_error", "Unable to access reminders", null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        try {
            if (Reminders.acceptOpen(this, intent)) channel?.invokeMethod("reminderOpened", null)
        } catch (_: Exception) {
            // Keep the diary usable; channel calls can report reminder errors.
        }
    }
}
