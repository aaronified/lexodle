package io.github.aaronified.lexodle

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/// Holds the app in the foreground while a download goes on, so Android does not
/// stop it when the player leaves the app. It downloads nothing itself: the app
/// does, and this keeps the process alive and shows the progress in a
/// notification. Started and stopped by the app through [MainActivity]'s
/// keepalive channel.
class DownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
            ACTION_PROGRESS -> notify(intent.getIntExtra(EXTRA_PERCENT, 0), null)
            else -> {
                val title = intent?.getStringExtra(EXTRA_TITLE) ?: getString(R.string.download_title)
                lastChannel = intent?.getStringExtra(EXTRA_CHANNEL)
                lastTitle = title
                val n = build(title, 0)
                if (Build.VERSION.SDK_INT >= 29) {
                    startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
                } else {
                    startForeground(ID, n)
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun notify(percent: Int, title: String?) {
        val n = build(title ?: lastTitle ?: getString(R.string.download_title), percent)
        getSystemService(NotificationManager::class.java).notify(ID, n)
    }

    private fun build(title: String, percent: Int): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    lastChannel ?: getString(R.string.download_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        // Android 12 and later holds a service's notification back some ten
        // seconds unless told not to: a short download would show nothing
        if (Build.VERSION.SDK_INT >= 31) {
            b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText("$percent%")
            .setProgress(100, percent, false)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .build()
    }

    companion object {
        const val ACTION_STOP = "io.github.aaronified.lexodle.STOP_DOWNLOAD"
        const val ACTION_PROGRESS = "io.github.aaronified.lexodle.PROGRESS_DOWNLOAD"
        const val EXTRA_TITLE = "title"
        const val EXTRA_PERCENT = "percent"
        const val EXTRA_CHANNEL = "channel"
        private const val CHANNEL = "downloads"
        private const val ID = 4107
        private var lastTitle: String? = null
        private var lastChannel: String? = null

        fun start(context: Context, title: String?, channel: String?) {
            val i = Intent(context, DownloadService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_CHANNEL, channel)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i) else context.startService(i)
        }

        fun progress(context: Context, percent: Int) {
            context.startService(
                Intent(context, DownloadService::class.java)
                    .setAction(ACTION_PROGRESS)
                    .putExtra(EXTRA_PERCENT, percent),
            )
        }

        fun stop(context: Context) {
            context.startService(
                Intent(context, DownloadService::class.java).setAction(ACTION_STOP),
            )
        }
    }
}
