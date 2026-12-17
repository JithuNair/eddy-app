package com.kami.eddy

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import java.security.MessageDigest

class AnchorsNagService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var isRunning = false
    private var timeoutRunnable: Runnable? = null

    private val pulseRunnable = object : Runnable {
        override fun run() {
            if (!isRunning) return
            vibrateOnce()
            handler.postDelayed(this, INTERVAL_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_DONE, ACTION_STOP -> {
                stopNag(pausedByTimeout = false)
                return START_NOT_STICKY
            }
        }

        val confirmTagKey = intent?.getStringExtra(EXTRA_CONFIRM_TAG_KEY) ?: ""
        val salt = intent?.getStringExtra(EXTRA_SALT) ?: ""
        val maxMinutes = (intent?.getIntExtra(EXTRA_MAX_MINUTES, DEFAULT_MAX_MINUTES) ?: DEFAULT_MAX_MINUTES)
            .coerceIn(1, 3)

        val now = System.currentTimeMillis()
        prefs(this).edit()
            .putBoolean(KEY_ACTIVE, true)
            .putString(KEY_CONFIRM_TAG_KEY, confirmTagKey)
            .putString(KEY_SALT, salt)
            .putLong(KEY_STARTED_AT_MS, now)
            .putInt(KEY_MAX_MINUTES, maxMinutes)
            .apply()

        ensureChannel()
        val notification = buildOngoingNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        handler.removeCallbacks(pulseRunnable)
        timeoutRunnable?.let { handler.removeCallbacks(it) }
        isRunning = true
        vibrateOnce()
        handler.postDelayed(pulseRunnable, INTERVAL_MS)

        val maxMs = maxMinutes * 60_000L
        val timeout = Runnable { stopNag(pausedByTimeout = true) }
        timeoutRunnable = timeout
        handler.postDelayed(timeout, maxMs)

        onStateChanged?.invoke(true)
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopNag(pausedByTimeout = true)
    }

    override fun onDestroy() {
        isRunning = false
        handler.removeCallbacks(pulseRunnable)
        timeoutRunnable?.let { handler.removeCallbacks(it) }
        cancelVibrator()
        super.onDestroy()
    }

    private fun stopNag(pausedByTimeout: Boolean) {
        isRunning = false
        handler.removeCallbacks(pulseRunnable)
        timeoutRunnable?.let { handler.removeCallbacks(it) }
        cancelVibrator()
        clearPersistedState(this)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIFICATION_ID)
        if (pausedByTimeout) {
            ensureChannel()
            nm.notify(PAUSED_NOTIFICATION_ID, buildPausedNotification())
        } else {
            nm.cancel(PAUSED_NOTIFICATION_ID)
        }

        onStateChanged?.invoke(false)
        stopSelf()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Water check-in",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Active water check-in reminder until confirm tag tap"
            setSound(null, null)
            enableVibration(false)
        }
        nm.createNotificationChannel(channel)
    }

    private fun buildOngoingNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            10,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val doneIntent = Intent(this, AnchorsNagService::class.java).apply {
            action = ACTION_DONE
        }
        val donePending = PendingIntent.getService(
            this,
            11,
            doneIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Water check-in")
            .setContentText("Tap your confirm tag when you've had a sip.")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setContentIntent(openPending)
            .addAction(0, "Done", donePending)
            .build()
    }

    private fun buildPausedNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            12,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Water check-in paused")
            .setContentText("Tap to open Eddy.")
            .setOngoing(false)
            .setAutoCancel(true)
            .setSilent(true)
            .setContentIntent(openPending)
            .build()
    }

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun vibrateOnce() {
        val vibrator = getVibrator() ?: return
        if (!vibrator.hasVibrator()) return
        val pattern = longArrayOf(0, 350, 150, 350)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, -1)
        }
    }

    private fun cancelVibrator() {
        try {
            getVibrator()?.cancel()
        } catch (_: Exception) {
        }
    }

    companion object {
        const val PREFS_NAME = "eddy_anchors_nag"
        private const val KEY_ACTIVE = "active"
        private const val KEY_CONFIRM_TAG_KEY = "confirmTagKey"
        private const val KEY_SALT = "salt"
        private const val KEY_STARTED_AT_MS = "startedAtMs"
        private const val KEY_MAX_MINUTES = "maxMinutes"

        const val ACTION_START = "com.kami.eddy.action.WATER_NAG_START"
        const val ACTION_STOP = "com.kami.eddy.action.WATER_NAG_STOP"
        const val ACTION_DONE = "com.kami.eddy.action.WATER_NAG_DONE"

        const val EXTRA_CONFIRM_TAG_KEY = "confirmTagKey"
        const val EXTRA_SALT = "salt"
        const val EXTRA_MAX_MINUTES = "maxMinutes"

        private const val CHANNEL_ID = "eddy_anchors_nag"
        private const val NOTIFICATION_ID = 41001
        private const val PAUSED_NOTIFICATION_ID = 41002
        private const val INTERVAL_MS = 15_000L
        private const val DEFAULT_MAX_MINUTES = 3

        @Volatile
        var onStateChanged: ((Boolean) -> Unit)? = null

        private fun prefs(context: Context) =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        fun isActive(context: Context): Boolean {
            val p = prefs(context)
            if (!p.getBoolean(KEY_ACTIVE, false)) return false
            val startedAt = p.getLong(KEY_STARTED_AT_MS, 0L)
            val maxMin = p.getInt(KEY_MAX_MINUTES, DEFAULT_MAX_MINUTES).coerceIn(1, 3)
            if (startedAt <= 0L || System.currentTimeMillis() - startedAt > maxMin * 60_000L + 5_000L) {
                clearPersistedState(context)
                return false
            }
            return true
        }

        fun clearPersistedState(context: Context) {
            prefs(context).edit()
                .putBoolean(KEY_ACTIVE, false)
                .remove(KEY_CONFIRM_TAG_KEY)
                .remove(KEY_SALT)
                .remove(KEY_STARTED_AT_MS)
                .apply()
        }

        fun tryHandleConfirmTag(context: Context, ndefId: String?, uidHex: String?): Boolean {
            if (!isActive(context)) return false
            val p = prefs(context)
            val expectedKey = p.getString(KEY_CONFIRM_TAG_KEY, null) ?: return false
            val salt = p.getString(KEY_SALT, null) ?: return false
            if (expectedKey.isEmpty() || salt.isEmpty()) return false

            val candidates = mutableListOf<String>()
            if (!uidHex.isNullOrEmpty()) {
                candidates.add(sha256("$salt:uid:$uidHex"))
            }
            if (!ndefId.isNullOrEmpty()) {
                candidates.add(sha256("$salt:id:$ndefId"))
            }
            if (candidates.none { it == expectedKey }) return false

            val stopIntent = Intent(context, AnchorsNagService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(stopIntent)
            clearPersistedState(context)
            return true
        }

        private fun sha256(input: String): String {
            val digest = MessageDigest.getInstance("SHA-256")
            val bytes = digest.digest(input.toByteArray(Charsets.UTF_8))
            return bytes.joinToString("") { "%02x".format(it) }
        }
    }
}
