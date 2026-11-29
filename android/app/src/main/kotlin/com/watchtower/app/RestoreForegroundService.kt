package com.watchtower.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat

/**
 * RestoreForegroundService — keeps a backup restore alive while the user is
 * elsewhere.
 *
 * A Mihon/Tachiyomi backup can hold tens of thousands of chapters and the write
 * loop takes long enough for Android to suspend the app (Doze, app-standby, RAM
 * pressure) as soon as the screen turns off. This service promotes the process
 * to a `dataSync` foreground service for the duration of the restore.
 *
 * Life-cycle:
 *   start() → called by RestoreNotificationService when a restore begins.
 *   stop()  → called when the restore finishes or fails.
 *
 * The visible progress notification is posted from Dart (flutter_local
 * _notifications) on the same channel and id, so the user sees a single entry
 * whose bar advances instead of two competing ones.
 */
class RestoreForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "watchtower_restore"
        private const val NOTIF_ID = 9905

        const val ACTION_START = "com.watchtower.app.RESTORE_START"
        const val ACTION_STOP = "com.watchtower.app.RESTORE_STOP"

        const val EXTRA_TITLE = "title"

        fun start(context: Context, title: String) {
            val i = Intent(context, RestoreForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_TITLE, title)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(i)
            } else {
                context.startService(i)
            }
        }

        fun stop(context: Context) {
            val i = Intent(context, RestoreForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                // The service may already be gone; a background start is banned
                // on Android 12+ and would throw into the channel handler.
                context.startService(i)
            } catch (_: Exception) {
            }
        }
    }

    private lateinit var nm: NotificationManager

    override fun onCreate() {
        super.onCreate()
        nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Restauration",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Progression de la restauration d’une sauvegarde"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForegroundCompat()
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Restauration en cours…"
                val notification = buildNotification(title)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIF_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                    )
                } else {
                    startForeground(NOTIF_ID, notification)
                }
                return START_NOT_STICKY
            }
        }
    }

    /** Detach from the notification without cancelling it. */
    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(false)
        }
    }

    /**
     * The `dataSync` foreground-service budget (six hours per day on Android
     * 15) also applies to a restore. Android kills the process when it runs out,
     * so stop the service here instead of letting the system throw.
     */
    override fun onTimeout(startId: Int) {
        stopForegroundCompat()
        stopSelf(startId)
    }

    @RequiresApi(Build.VERSION_CODES.BAKLAVA)
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopForegroundCompat()
        stopSelf(startId)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun buildNotification(title: String) = NotificationCompat.Builder(this, CHANNEL_ID)
        .setContentTitle(title)
        .setContentText("Restauration de la sauvegarde…")
        .setSmallIcon(android.R.drawable.stat_sys_download)
        .setPriority(NotificationCompat.PRIORITY_LOW)
        .setOngoing(true)
        .setSilent(true)
        .setContentIntent(launchIntent())
        .build()

    /** Tapping the notification reopens the app instead of doing nothing. */
    private fun launchIntent(): PendingIntent? {
        val launch = packageManager.getLaunchIntentForPackage(packageName) ?: return null
        launch.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        else PendingIntent.FLAG_UPDATE_CURRENT
        return PendingIntent.getActivity(this, 0, launch, flags)
    }
}
