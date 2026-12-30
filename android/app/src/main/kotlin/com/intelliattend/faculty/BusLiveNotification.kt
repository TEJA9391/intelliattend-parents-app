package com.intelliattend.faculty

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

object BusLiveNotification {
    private const val CHANNEL_ID = "bus_live_trip_v4"
    private const val CHANNEL_NAME = "Bus Live Trip"
    private const val NOTIF_ID = 7701

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = mgr.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Live school bus tracking updates"
                    setShowBadge(false)
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
                }
                mgr.createNotificationChannel(channel)
            }
        }
    }

    fun showOrUpdate(
        context: Context,
        title: String,
        subtitle: String,
        origin: String,
        destination: String,
        eta: String,
        distanceText: String,
        progress: Int,
        indeterminate: Boolean,
        isMoving: Boolean
    ) {
        ensureChannel(context)

        val safeEta = when {
            eta.isBlank() || eta == "ETA --" || eta == "ETA unavailable" -> "ETA unavailable"
            else -> eta
        }
        val safeSubtitle = subtitle.ifBlank { "Bus is waiting for departure" }
        val originLabel = origin.ifBlank { "Pickup Point" }
        val destLabel = destination.ifBlank { "Campus" }

        val big = RemoteViews(context.packageName, R.layout.notification_bus_trip_live).apply {
            setTextViewText(R.id.bus_live_title, title)
            setTextViewText(R.id.bus_live_subtitle, safeSubtitle)
            setTextViewText(R.id.bus_live_distance, distanceText.ifBlank { "Covered: --  |  Left: --" })
            setTextViewText(R.id.bus_live_origin, originLabel)
            setTextViewText(R.id.bus_live_destination, destLabel)
            setTextViewText(R.id.bus_live_eta, safeEta)
            setProgressBar(R.id.bus_live_progress, 1000, progress.coerceIn(0, 1000), indeterminate)
            // Green dot stays at start; bus position is represented by progress fill.
            setTextViewText(R.id.bus_live_start_dot, "●")
            setTextViewText(R.id.bus_live_end_dot, "●")
        }

        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            context,
            1001,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Collapsed: standard template for OEM compatibility. Expanded: custom card
        // following the provided reference (IntelliAttend logo + route tracker).
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_bus)
            .setContentTitle(title)
            .setContentText(safeSubtitle)
            .setSubText(safeEta)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setAutoCancel(false)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomBigContentView(big)

        try {
            NotificationManagerCompat.from(context).notify(NOTIF_ID, builder.build())
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted; ignore safely.
        }
    }

    fun cancel(context: Context) {
        try {
            NotificationManagerCompat.from(context).cancel(NOTIF_ID)
        } catch (_: Exception) {
        }
    }
}
