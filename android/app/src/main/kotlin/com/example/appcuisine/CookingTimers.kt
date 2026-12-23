package com.example.appcuisine

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import org.json.JSONArray

/**
 * Rings the cooking timers on time, with the phone locked or another app in front.
 * A foreground service and not an alarm: without the exact-alarm permission, buried in Settings, Android may ring an
 * alarm minutes late, and a dish burns. It also shows the time left on the lock screen.
 */
class CookingTimers : Service() {
    private data class Timer(val id: Int, val at: Long, val title: String, val body: String)

    private val handler = Handler(Looper.getMainLooper())
    private var timers = listOf<Timer>()
    private var stopLabel = "Stop"
    private var player: MediaPlayer? = null
    private var ringing: Timer? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private val manager get() = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_SILENCE) {
            silence()
            update()
            return START_REDELIVER_INTENT
        }
        val list = JSONArray(intent?.getStringExtra("timers") ?: "[]")
        stopLabel = intent?.getStringExtra("stop") ?: stopLabel
        timers = (0 until list.length()).map { i ->
            val t = list.getJSONObject(i)
            Timer(t.getInt("id"), t.getLong("at"), t.getString("title"), t.getString("body"))
        }
        rang.retainAll(timers.map { it.id }.toSet())
        // Stopped from the app: stop the sound too.
        if (ringing != null && timers.none { it.id == ringing?.id }) silence()
        update()
        return START_REDELIVER_INTENT
    }

    /** Shows the next timer, waits for it, and leaves once nothing runs or rings. */
    private fun update() {
        handler.removeCallbacksAndMessages(null)
        val next = timers.filter { it.id !in rang }.minByOrNull { it.at }
        // Android wants this call after every start, even to stop right after.
        val notification = if (ringing != null) alertNotification(ringing!!) else runningNotification(next)
        val shown = if (ringing != null) RINGING_ID else RUNNING_ID
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(shown, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(shown, notification)
        }
        manager.cancel(if (shown == RINGING_ID) RUNNING_ID else RINGING_ID)
        if (next == null && ringing == null) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }
        // The countdown goes on with the processor asleep: keep it awake until the last timer.
        val last = timers.maxOfOrNull { it.at } ?: 0L
        val needed = maxOf(last - System.currentTimeMillis(), 0L) + RING_FOR + 5_000
        if (wakeLock == null) {
            wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ribo:minuteur").apply { setReferenceCounted(false) }
        }
        wakeLock?.acquire(needed)
        if (next != null) handler.postDelayed({ ring(next) }, maxOf(next.at - System.currentTimeMillis(), 0L))
        if (ringing != null) handler.postDelayed({ silence(); update() }, RING_FOR)
    }

    private fun ring(timer: Timer) {
        // The phone's clock moved or the wait was cut short: wait for the rest.
        if (timer.at - System.currentTimeMillis() > 500) return update()
        silence()
        rang.add(timer.id)
        ringing = timer
        val sound = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        player = try {
            MediaPlayer().apply {
                setAudioAttributes(sound)
                assets.openFd("flutter_assets/assets/minuteur.wav").use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                isLooping = true
                prepare()
                start()
            }
        } catch (e: Exception) {
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let { uri ->
                try {
                    MediaPlayer().apply { setAudioAttributes(sound); setDataSource(this@CookingTimers, uri); isLooping = true; prepare(); start() }
                } catch (_: Exception) {
                    null // It still vibrates and shows.
                }
            }
        }
        vibrator()?.let {
            val pattern = longArrayOf(0, 500, 700)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                it.vibrate(VibrationEffect.createWaveform(pattern, 0), sound)
            } else {
                @Suppress("DEPRECATION") it.vibrate(pattern, 0)
            }
        }
        update()
    }

    @Suppress("DEPRECATION")
    private fun vibrator() = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator

    private fun silence() {
        player?.release()
        player = null
        vibrator()?.cancel()
        ringing = null
    }

    private fun builder(channel: String, name: String, importance: Int): Notification.Builder {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // The service plays the sound itself: the channel stays quiet, or it would ring twice.
            manager.createNotificationChannel(NotificationChannel(channel, name, importance).apply { setSound(null, null); enableVibration(false) })
            Notification.Builder(this, channel)
        } else {
            Notification.Builder(this)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return builder.setSmallIcon(R.drawable.ic_stat_ribo).setColor(0xFF1E5B45.toInt()).setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(true)
    }

    private fun runningNotification(next: Timer?): Notification =
        builder("ribo_minuteurs", "Minuteurs de cuisson / Cooking timers", NotificationManager.IMPORTANCE_LOW).apply {
            setCategory(Notification.CATEGORY_PROGRESS)
            setContentTitle(next?.title ?: "Ribo")
            if (next != null) {
                setWhen(next.at)
                setShowWhen(true)
                setUsesChronometer(true)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) setChronometerCountDown(true)
            }
        }.build()

    private fun alertNotification(timer: Timer): Notification {
        val stop = PendingIntent.getService(
            this, 1, Intent(this, CookingTimers::class.java).setAction(ACTION_SILENCE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return builder("ribo_minuteur_fini", "Minuteur terminé / Timer done", NotificationManager.IMPORTANCE_HIGH)
            .setCategory(Notification.CATEGORY_ALARM)
            .setContentTitle(timer.body)
            .setContentText(timer.title)
            .addAction(Notification.Action.Builder(null, stopLabel, stop).build())
            .build()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        silence()
        if (wakeLock?.isHeld == true) wakeLock?.release()
        super.onDestroy()
    }

    companion object {
        /** Outlives the service: a timer stopped from the notification must not ring again with the next one. */
        private val rang = mutableSetOf<Int>()

        private const val ACTION_SILENCE = "ribo.SILENCE"
        private const val RUNNING_ID = 9001
        private const val RINGING_ID = 9002
        private const val RING_FOR = 60_000L

        /** Replaces every timer. Called with the app in front, the only time Android lets the service start. */
        fun sync(context: Context, timers: List<Map<*, *>>, stop: String) {
            val intent = Intent(context, CookingTimers::class.java)
            if (timers.isEmpty()) {
                context.stopService(intent)
                return
            }
            val list = JSONArray()
            for (t in timers) {
                list.put(
                    org.json.JSONObject().put("id", (t["id"] as Number).toInt()).put("at", (t["at"] as Number).toLong())
                        .put("title", t["title"] as String).put("body", t["body"] as String),
                )
            }
            intent.putExtra("timers", list.toString()).putExtra("stop", stop)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent) else context.startService(intent)
        }
    }
}
