package com.example.appcuisine

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Ribo's reminders, scheduled on the phone with AlarmManager: no server, no extra package.
 * What is scheduled is kept in SharedPreferences so a reboot can schedule it again.
 * Alarms are inexact (no exact-alarm permission): a few minutes of drift is fine for « what are we eating today? ».
 */
object RiboReminders {
    private const val PREFS = "ribo_reminders"
    private const val CHANNEL = "ribo_rappels"
    const val DAILY_ID = 1

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun alarms(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pending(context: Context, id: Int, title: String?, body: String?, flags: Int): PendingIntent? {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = "ribo.REMINDER.$id"
            putExtra("id", id)
            if (title != null) putExtra("title", title)
            if (body != null) putExtra("body", body)
        }
        return PendingIntent.getBroadcast(context, id, intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun cancel(context: Context, id: Int) {
        pending(context, id, null, null, PendingIntent.FLAG_NO_CREATE)?.let {
            alarms(context).cancel(it)
            it.cancel()
        }
    }

    private fun at(context: Context, id: Int, time: Long, title: String, body: String) {
        val intent = pending(context, id, title, body, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        alarms(context).set(AlarmManager.RTC_WAKEUP, time, intent)
    }

    fun scheduleDaily(context: Context, hour: Int, minute: Int, title: String, body: String) {
        prefs(context).edit()
            .putString("daily", JSONObject().put("hour", hour).put("minute", minute).put("title", title).put("body", body).toString())
            .apply()
        armDaily(context)
    }

    fun cancelDaily(context: Context) {
        prefs(context).edit().remove("daily").apply()
        cancel(context, DAILY_ID)
    }

    /** Arms the next daily reminder, today if its time has not passed, otherwise tomorrow. */
    fun armDaily(context: Context) {
        val saved = prefs(context).getString("daily", null) ?: return
        val daily = JSONObject(saved)
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, daily.getInt("hour"))
            set(Calendar.MINUTE, daily.getInt("minute"))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis() + 60_000) add(Calendar.DAY_OF_YEAR, 1)
        }
        at(context, DAILY_ID, next.timeInMillis, daily.getString("title"), daily.getString("body"))
    }

    fun scheduleExpiry(context: Context, alerts: List<Map<*, *>>) {
        // Parse everything first: a bad entry throws here, before any armed alert is cancelled.
        val kept = JSONArray()
        for (a in alerts) {
            val id = (a["id"] as? Number)?.toInt() ?: throw IllegalArgumentException("id")
            val time = (a["at"] as? Number)?.toLong() ?: throw IllegalArgumentException("at")
            if (id == DAILY_ID || time <= System.currentTimeMillis()) continue
            kept.put(JSONObject().put("id", id).put("at", time).put("title", a["title"]).put("body", a["body"]))
        }
        val old = JSONArray(prefs(context).getString("expiry", "[]"))
        for (i in 0 until old.length()) cancel(context, old.getJSONObject(i).getInt("id"))
        prefs(context).edit().putString("expiry", kept.toString()).apply()
        armExpiry(context)
    }

    private fun armExpiry(context: Context) {
        val saved = JSONArray(prefs(context).getString("expiry", "[]"))
        for (i in 0 until saved.length()) {
            val a = saved.getJSONObject(i)
            if (a.getLong("at") > System.currentTimeMillis()) at(context, a.getInt("id"), a.getLong("at"), a.getString("title"), a.getString("body"))
        }
    }

    /** After a reboot, every alarm is gone: arm them again. */
    fun rearm(context: Context) {
        armDaily(context)
        armExpiry(context)
    }

    fun show(context: Context, id: Int, title: String, body: String) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Rappels / Reminders", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Le plat du jour et les ingrédients à utiliser vite / Today’s dish and food to use soon"
                },
            )
        }
        val open = PendingIntent.getActivity(
            context, id,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_ribo)
            .setColor(0xFF1E5B45.toInt())
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        // Without the permission (Android 13+), the system drops it silently: nothing to handle here.
        manager.notify(id, notification)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", 0)
        RiboReminders.show(context, id, intent.getStringExtra("title") ?: "Ribo", intent.getStringExtra("body") ?: "")
        if (id == RiboReminders.DAILY_ID) RiboReminders.armDaily(context)
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == "android.intent.action.MY_PACKAGE_REPLACED") {
            RiboReminders.rearm(context)
        }
    }
}
