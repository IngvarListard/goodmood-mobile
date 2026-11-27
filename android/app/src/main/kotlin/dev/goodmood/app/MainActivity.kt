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
    private lateinit var portability: Portability
    private val reminderExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()
    private val reminderResults = mutableSetOf<MethodChannel.Result>()
    private var reminderClosed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        reminderExecutor.execute {
            try { Reminders.acceptOpen(applicationContext, intent) } catch (_: Exception) { }
        }
    }
    override fun onStart() {
        super.onStart()
        if (::portability.isInitialized) portability.onStart()
    }

    override fun onStop() {
        if (::portability.isInitialized) portability.onStop()
        super.onStop()
    }

    override fun onDestroy() {
        reminderClosed = true
        channel?.setMethodCallHandler(null)
        reminderResults.forEach { it.error("reminder_error", "Unable to access reminders", null) }
        reminderResults.clear()
        pendingPermission = null
        reminderExecutor.shutdownNow()
        if (::portability.isInitialized) portability.close()
        super.onDestroy()
    }


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        portability = Portability(this, flutterEngine.dartExecutor.binaryMessenger)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.goodmood.app/reminders").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "read", "takeLaunch", "readLegacyConfiguration", "reconcile" -> {
                            if (call.arguments != null) {
                                result.error("invalid_arguments", "Unexpected arguments", null)
                            } else {
                                reminderWork(result) {
                                    when (call.method) {
                                        "read" -> Reminders.snapshot(applicationContext)
                                        "takeLaunch" -> Reminders.takeLaunch(applicationContext)
                                        "readLegacyConfiguration" -> Reminders.readLegacyConfiguration(applicationContext)
                                        else -> Reminders.reconcile(applicationContext)
                                    }
                                }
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

    private fun reminderWork(result: MethodChannel.Result, work: () -> Any?) {
        reminderResults.add(result)
        reminderExecutor.execute {
            try {
                val value = work()
                runOnUiThread {
                    if (reminderResults.remove(result)) result.success(value)
                }
            } catch (_: Exception) {
                runOnUiThread {
                    if (reminderResults.remove(result)) result.error("reminder_error", "Unable to access reminders", null)
                }
            }
        }
    }

    private fun writeReminder(slot: Int, enabled: Boolean, minute: Int?, result: MethodChannel.Result) {
        reminderResults.add(result)
        reminderExecutor.execute {
            try {
                val snapshot = Reminders.snapshot(applicationContext)
                @Suppress("UNCHECKED_CAST")
                val slots = snapshot["slots"] as List<Map<String, Any?>>
                val newlyEnabled = enabled && slots[slot]["enabled"] == false
                runOnUiThread {
                    if (!reminderResults.contains(result)) return@runOnUiThread
                    if (newlyEnabled && Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        if (pendingPermission != null) {
                            reminderResults.remove(result)
                            result.error("permission_pending", "Notification permission is already being requested", null)
                        } else {
                            pendingPermission = Triple(slot, minute!!, result)
                            try { requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 341) }
                            catch (_: Exception) {
                                pendingPermission = null
                                reminderResults.remove(result)
                                result.error("reminder_error", "Unable to access reminders", null)
                            }
                        }
                    } else {
                        reminderWork(result) {
                            if (!newlyEnabled || snapshot["available"] == true) Reminders.write(applicationContext, slot, enabled, minute)
                            Reminders.snapshot(applicationContext)
                        }
                    }
                }
            } catch (_: Exception) {
                runOnUiThread {
                    if (reminderResults.remove(result)) result.error("reminder_error", "Unable to access reminders", null)
                }
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 341) return
        val pending = pendingPermission ?: return
        pendingPermission = null
        val granted = permissions.size == 1 && permissions[0] == android.Manifest.permission.POST_NOTIFICATIONS &&
            grantResults.size == 1 && grantResults[0] == PackageManager.PERMISSION_GRANTED
        reminderWork(pending.third) {
            if (granted && Reminders.available(applicationContext)) {
                Reminders.write(applicationContext, pending.first, true, pending.second)
            }
            Reminders.snapshot(applicationContext)
        }
    }

    @Deprecated("Activity result API used by the system picker and credential confirmation")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        portability.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (!reminderClosed) reminderExecutor.execute {
            try {
                if (Reminders.acceptOpen(applicationContext, intent)) runOnUiThread {
                    if (!reminderClosed) channel?.invokeMethod("reminderOpened", null)
                }
            } catch (_: Exception) { }
        }
    }
}
