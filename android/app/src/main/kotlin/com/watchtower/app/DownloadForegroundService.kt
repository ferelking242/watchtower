package com.watchtower.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.IBinder
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat

/**
 * DownloadForegroundService — keeps Watchtower's download queue alive
 * even when the user switches away from the app.
 *
 * Android kills background processes aggressively (RAM pressure, Doze, app
 * standby buckets).  A Foreground Service with an ongoing notification is the
 * only reliable way to prevent this without rooting the device.
 *
 * Life-cycle:
 *   start()  → called by BackgroundKeepAlive when the queue becomes active.
 *   update() → called periodically with the current active-download count.
 *   stop()   → called when the queue drains to zero.
 *
 * The service is START_NOT_STICKY: after a process kill there is no queue left
 * to show, and Dart re-issues start() on the next tick. Android 15 also caps a
 * `dataSync` service at six hours per day, so onTimeout() stops it gracefully
 * instead of letting the system abort the process.
 */
class DownloadForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID  = "watchtower_downloads"
        private const val NOTIF_ID    = 7001
        private const val SUMMARY_ID  = 7002

        const val ACTION_START  = "com.watchtower.app.DOWNLOAD_START"
        const val ACTION_STOP   = "com.watchtower.app.DOWNLOAD_STOP"
        const val ACTION_UPDATE = "com.watchtower.app.DOWNLOAD_UPDATE"
        /** Fired on the Flutter channel when Android revokes the service. */
        const val ACTION_TIMEOUT = "com.watchtower.app.DOWNLOAD_SERVICE_TIMEOUT"

        /**
         * Android 15 gives a `dataSync` foreground service six hours per day,
         * then calls Service.onTimeout(). Failing to stop there is a
         * RemoteServiceException (ForegroundServiceDidNotStopInTimeException)
         * that kills the whole process, downloads included. The deadline is
         * persisted so Dart can keep the queue running in the foreground
         * instead of repeatedly restarting a service the system will kill.
         */
        const val PREFS = "watchtower_fgs"
        const val PREF_TIMEOUT_AT = "download_timeout_at_ms"

        const val EXTRA_COUNT    = "count"
        const val EXTRA_TITLE    = "notif_title"
        const val EXTRA_SUBTITLE = "notif_subtitle"
        const val EXTRA_PROGRESS = "notif_progress"  // 0-100, -1 = indeterminate
        const val EXTRA_DOWNLOADED_BYTES = "downloaded_bytes"
        const val EXTRA_TOTAL_BYTES = "total_bytes"
        const val EXTRA_SPEED_MBS = "speed_mbs"
        const val EXTRA_ETA_SECONDS = "eta_seconds"
        const val EXTRA_QUALITY = "quality"
        // Absolute path of the series cover, so the card can show the artwork.
        // A file path rather than a bitmap: decoding once here beats shipping
        // pixel data through the method channel on every progress tick.
        const val EXTRA_COVER_PATH = "cover_path"
        private const val GROUP_KEY = "com.watchtower.app.DOWNLOADS"

        // ── Static helpers called from MainActivity MethodChannel ─────────────

        fun start(context: Context, count: Int = 0, title: String = "Téléchargement en cours…",
                  subtitle: String = "", progress: Int = -1, downloadedBytes: Long = 0,
                  totalBytes: Long? = null, speedMbs: Double = 0.0,
                  etaSeconds: Int? = null, quality: String = "",
                  coverPath: String? = null) {
            val i = intent(context, ACTION_START).apply {
                putExtra(EXTRA_COUNT,    count)
                putExtra(EXTRA_TITLE,   title)
                putExtra(EXTRA_SUBTITLE, subtitle)
                putExtra(EXTRA_PROGRESS, progress)
                putExtra(EXTRA_DOWNLOADED_BYTES, downloadedBytes)
                totalBytes?.let { putExtra(EXTRA_TOTAL_BYTES, it) }
                putExtra(EXTRA_SPEED_MBS, speedMbs)
                etaSeconds?.let { putExtra(EXTRA_ETA_SECONDS, it) }
                putExtra(EXTRA_QUALITY, quality)
                coverPath?.let { putExtra(EXTRA_COVER_PATH, it) }
            }
            safeStart(context, i, foreground = true)
        }

        /** Starts or refreshes the service; never throws into Dart. */
        private fun safeStart(context: Context, i: Intent, foreground: Boolean) {
            try {
                if (foreground && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                    context.startForegroundService(i)
                else
                    context.startService(i)
            } catch (_: Exception) {
                // Background start banned (Android 12+), or the service was
                // already gone. A notification refresh must never crash the
                // app; the next queue tick will try again.
            }
        }

        fun update(context: Context, count: Int, title: String = "Téléchargement en cours…",
                   subtitle: String = "", progress: Int = -1, downloadedBytes: Long = 0,
                   totalBytes: Long? = null, speedMbs: Double = 0.0,
                   etaSeconds: Int? = null, quality: String = "",
                   coverPath: String? = null) {
            val i = intent(context, ACTION_UPDATE).apply {
                putExtra(EXTRA_COUNT,    count)
                putExtra(EXTRA_TITLE,   title)
                putExtra(EXTRA_SUBTITLE, subtitle)
                putExtra(EXTRA_PROGRESS, progress)
                putExtra(EXTRA_DOWNLOADED_BYTES, downloadedBytes)
                totalBytes?.let { putExtra(EXTRA_TOTAL_BYTES, it) }
                putExtra(EXTRA_SPEED_MBS, speedMbs)
                etaSeconds?.let { putExtra(EXTRA_ETA_SECONDS, it) }
                putExtra(EXTRA_QUALITY, quality)
                coverPath?.let { putExtra(EXTRA_COVER_PATH, it) }
            }
            // Promote on update too: the service may have been killed while
            // the queue kept running, and a plain background start would
            // never post a notification.
            safeStart(context, i, foreground = true)
        }

        fun stop(context: Context) {
            try {
                // stopService works from the background, removes the ongoing
                // notification, and never starts anything.
                context.stopService(Intent(context, DownloadForegroundService::class.java))
            } catch (_: Exception) {
            }
        }

        private fun intent(context: Context, action: String) =
            Intent(context, DownloadForegroundService::class.java).also { it.action = action }
    }

    private lateinit var nm: NotificationManager

    /** Whether startForeground() already succeeded for the current run. */
    private var isForeground = false

    override fun onCreate() {
        super.onCreate()
        nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Téléchargements Watchtower",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Garde les téléchargements actifs en arrière-plan"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // Nothing to show and, without the queue's payload, nothing to
            // refresh: stop instead of leaving an "X téléchargements" entry up
            // for a queue that no longer exists in this process.
            stopSelf(startId)
            return START_NOT_STICKY
        }
        if (intent.action == ACTION_STOP) {
            nm.cancel(SUMMARY_ID)
            if (isForeground) {
                stopForegroundCompat(remove = true)
                isForeground = false
            }
            stopSelf(startId)
            return START_NOT_STICKY
        }

        val count    = intent.getIntExtra(EXTRA_COUNT, 0)
        val title    = intent.getStringExtra(EXTRA_TITLE)    ?: "Téléchargement en cours…"
        val subtitle = intent.getStringExtra(EXTRA_SUBTITLE) ?: ""
        val progress = intent.getIntExtra(EXTRA_PROGRESS, -1)
        val downloadedBytes = intent.getLongExtra(EXTRA_DOWNLOADED_BYTES, 0)
        val totalBytes = intent.getLongExtra(EXTRA_TOTAL_BYTES, -1)?.takeIf { it > 0 }
        val speedMbs = intent.getDoubleExtra(EXTRA_SPEED_MBS, 0.0)
        val etaSeconds = intent.getIntExtra(EXTRA_ETA_SECONDS, -1)?.takeIf { it >= 0 }
        val quality = intent.getStringExtra(EXTRA_QUALITY) ?: ""
        val coverPath = intent.getStringExtra(EXTRA_COVER_PATH)

        // ACTION_UPDATE can arrive before any ACTION_START has promoted the
        // service. It used to fall through without calling startForeground(),
        // and Android aborted the process ten seconds later with
        // ForegroundServiceDidNotStartInTimeException.
        val notif = buildNotif(
            count, title, subtitle, progress, downloadedBytes,
            totalBytes, speedMbs, etaSeconds, quality, coverPath,
        )
        if (!ensureForeground(notif)) return START_NOT_STICKY

        if (count > 1) {
            nm.notify(SUMMARY_ID, buildSummaryNotif(count))
        } else {
            nm.cancel(SUMMARY_ID)
        }
        // Not sticky: a process that Android killed mid-download must not
        // resurrect an empty notification. Dart re-issues start() when it has
        // a queue to show.
        return START_NOT_STICKY
    }

    /**
     * Promotes the service to foreground, or refreshes its notification.
     *
     * Returns false when Android refuses the promotion (background start
     * restriction, or the notification permission was revoked). The caller
     * then stops the service: leaving it running without a foreground
     * notification is exactly what the system aborts the process for.
     */
    private fun ensureForeground(notif: Notification): Boolean {
        if (isForeground) {
            nm.notify(NOTIF_ID, notif)
            return true
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                // Android 14+ requires the foreground service type to be passed
                startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(NOTIF_ID, notif)
            }
            isForeground = true
            true
        } catch (e: Exception) {
            isForeground = false
            stopSelf()
            false
        }
    }

    /**
     * Android 15+ `dataSync` deadline (six hours per day) and Android 16's
     * per-type variant. Stopping here is mandatory: otherwise the system
     * raises ForegroundServiceDidNotStopInTimeException, which kills the
     * process and every running download with it.
     */
    override fun onTimeout(startId: Int) {
        handleTimeout(startId)
    }

    @RequiresApi(Build.VERSION_CODES.BAKLAVA)
    override fun onTimeout(startId: Int, fgsType: Int) {
        handleTimeout(startId)
    }

    private fun handleTimeout(startId: Int) {
        isForeground = false
        getSharedPreferences(PREFS, MODE_PRIVATE).edit()
            .putLong(PREF_TIMEOUT_AT, System.currentTimeMillis())
            .apply()
        nm.cancel(SUMMARY_ID)
        stopForegroundCompat(remove = true)
        stopSelf(startId)
        // Dart pauses the queue and tells the user instead of restarting a
        // service Android will kill again on the next tick.
        MainActivity.notifyDownloadServiceTimeout()
    }

    private fun stopForegroundCompat(remove: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(if (remove) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(remove)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun buildNotif(
        count: Int,
        title: String,
        subtitle: String = "",
        progress: Int = -1,
        downloadedBytes: Long = 0,
        totalBytes: Long? = null,
        speedMbs: Double = 0.0,
        etaSeconds: Int? = null,
        quality: String = "",
        coverPath: String? = null,
    ): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pi = PendingIntent.getActivity(
            this, 0, launchIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val displayedTotalBytes = totalBytes?.takeIf { it > 0 }
        val displayedEtaSeconds = etaSeconds
        val transferDetails = mutableListOf<String>()
        if (downloadedBytes > 0) {
            transferDetails += if (displayedTotalBytes != null) {
                "${formatBytes(downloadedBytes)} / ${formatBytes(displayedTotalBytes)}"
            } else {
                "${formatBytes(downloadedBytes)} téléchargés"
            }
        }
        if (speedMbs > 0.05) {
            transferDetails += "%.1f MB/s".format(speedMbs)
        }
        if (displayedEtaSeconds != null && progress in 0..99) {
            transferDetails += "reste ${formatDuration(displayedEtaSeconds)}"
        }
        if (quality.isNotBlank()) {
            transferDetails += quality
        }
        val notificationTitle = title.ifBlank { "Watchtower" }
        val body = listOf(
            transferDetails.joinToString(" · ").ifEmpty {
                when {
                    count > 1  -> "$count téléchargements en cours"
                    count == 1 -> "Téléchargement"
                    else       -> "En attente…"
                }
            },
            subtitle,
        )
            .filter { it.isNotEmpty() }
            .joinToString(" • ")
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(notificationTitle)
            .setContentText(body)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(pi)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOnlyAlertOnce(true)
            .setGroup(GROUP_KEY)
            .setSubText(if (count > 1) "$count téléchargements actifs" else "Watchtower")
            // Show a determinate progress bar when we know the percentage,
            // or an indeterminate spinner while the download is starting up.
            .setProgress(
                100,
                if (progress in 0..100) progress else 0,
                progress < 0   // indeterminate when progress == -1
            )

        if (body.isNotEmpty()) {
            builder.setStyle(
                NotificationCompat.BigTextStyle()
                    .bigText(body)
                    .setBigContentTitle(notificationTitle)
            )
        }

        decodeCover(coverPath)?.let { builder.setLargeIcon(it) }

        return builder.build()
    }

    private fun buildSummaryNotif(count: Int): Notification =
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Téléchargements Watchtower")
            .setContentText("$count téléchargements actifs")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setGroup(GROUP_KEY)
            .setGroupSummary(true)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()

    // Progress ticks arrive several times a second, so the decoded poster is
    // memoised: decoding the same file on every tick would burn CPU for a
    // notification the user is not even looking at most of the time.
    private var coverCachePath: String? = null
    private var coverCacheBitmap: Bitmap? = null

    // Decodes the series cover, returning null for a missing or unreadable
    // file so a broken poster never hides the notification itself.
    private fun decodeCover(path: String?): Bitmap? {
        val trimmed = path?.trim().orEmpty()
        if (trimmed.isEmpty()) return null
        if (trimmed == coverCachePath) return coverCacheBitmap
        val decoded = try {
            BitmapFactory.decodeFile(trimmed)
        } catch (e: Throwable) {
            null
        }
        coverCachePath = trimmed
        coverCacheBitmap = decoded
        return decoded
    }

    private fun formatBytes(bytes: Long): String = when {
        bytes >= 1024L * 1024L * 1024L ->
            "%.1f GB".format(bytes / (1024.0 * 1024.0 * 1024.0))
        bytes >= 1024L * 1024L ->
            "%.1f MB".format(bytes / (1024.0 * 1024.0))
        bytes >= 1024L ->
            "%.1f KB".format(bytes / 1024.0)
        else -> "$bytes B"
    }

    private fun formatDuration(seconds: Int): String {
        if (seconds < 60) return "${seconds}s"
        val minutes = seconds / 60
        val remainingSeconds = seconds % 60
        return if (minutes < 60) {
            "${minutes}m ${remainingSeconds}s"
        } else {
            "${minutes / 60}h ${minutes % 60}m"
        }
    }
}
