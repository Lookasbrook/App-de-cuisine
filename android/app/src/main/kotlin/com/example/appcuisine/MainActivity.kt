package com.example.appcuisine

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ribo/reminders").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestNotifications(result)
                "scheduleDaily" -> {
                    RiboReminders.scheduleDaily(
                        this,
                        call.argument<Int>("hour") ?: 17,
                        call.argument<Int>("minute") ?: 0,
                        call.argument<String>("title") ?: "Ribo",
                        call.argument<String>("body") ?: "",
                    )
                    result.success(null)
                }
                "cancelDaily" -> {
                    RiboReminders.cancelDaily(this)
                    result.success(null)
                }
                "scheduleExpiry" -> {
                    try {
                        @Suppress("UNCHECKED_CAST")
                        RiboReminders.scheduleExpiry(this, (call.arguments as? List<Map<*, *>>) ?: emptyList())
                        result.success(null)
                    } catch (e: RuntimeException) {
                        result.error("rappels", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ribo/timers").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestNotifications(result)
                "sync" -> try {
                    CookingTimers.sync(this, call.argument<List<Map<*, *>>>("timers") ?: emptyList(), call.argument<String>("stop") ?: "Stop")
                    // The service rings by itself, even with the app in front.
                    result.success(true)
                } catch (e: RuntimeException) {
                    result.error("minuteurs", e.message, null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATIONS_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATIONS_REQUEST) return
        permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        permissionResult = null
    }

    override fun onDestroy() {
        // A recreated activity never gets the answer: settle the pending call with what is true now.
        permissionResult?.success(
            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED,
        )
        permissionResult = null
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATIONS_REQUEST = 4207
    }
}
