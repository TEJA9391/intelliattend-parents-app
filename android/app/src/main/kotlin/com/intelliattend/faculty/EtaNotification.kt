package com.intelliattend.faculty

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

object EtaNotification {
    private const val CHANNEL_ID = "bus_eta"
    private const val CHANNEL_NAME = "Bus ETA"
    private const val NOTIF_ID = 7701

    // Reused bitmap to avoid per-tick allocations.
    private var progressBitmap: Bitmap? = null

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = mgr.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "Live school bus ETA updates"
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
        statusText: String,
        etaLabel: String,
        etaSubLabel: String,
        etaCaption: String,
        progressPercent: Int,
        driverName: String,
        driverPhone: String,
        completed: Boolean,
        isHomeTrip: Boolean
    ) {
        ensureChannel(context)

        val p = progressPercent.coerceIn(0, 100)
        val bitmap = getOrCreateBitmap()
        drawProgress(bitmap, p)
        val collapsedTitle = if (completed) {
            "$title · $etaLabel"
        } else {
            val eta = if (etaLabel == "--") "ETA unavailable" else "$etaLabel${if (etaSubLabel.isNotBlank()) " $etaSubLabel" else ""} away"
            "$title · $eta"
        }

        val collapsed = RemoteViews(context.packageName, R.layout.notification_eta_collapsed).apply {
            setTextViewText(R.id.eta_collapsed_title, collapsedTitle)
            setImageViewBitmap(R.id.eta_progress_image, bitmap)
        }

        val expanded = RemoteViews(context.packageName, R.layout.notification_eta).apply {
            setTextViewText(R.id.eta_status, statusText)
            setTextViewText(R.id.eta_subtitle, title)
            setTextViewText(R.id.eta_time, etaLabel)
            setTextViewText(R.id.eta_time_sub, etaSubLabel)
            setTextViewText(R.id.eta_caption, etaCaption.replace("\\n", "\n"))
            setTextViewText(R.id.eta_driver_name, driverName.ifBlank { "Driver" })
            val initial = (driverName.trim().firstOrNull() ?: 'D').uppercaseChar().toString()
            setTextViewText(R.id.eta_avatar, initial)
            setImageViewBitmap(R.id.eta_progress_image, bitmap)
        }

        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
        val contentIntent = PendingIntent.getActivity(
            context,
            1001,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Call action (expanded view). Only if phone present.
        val phone = driverPhone.trim()
        if (phone.isNotEmpty()) {
            val dialIntent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:$phone"))
            val dialPending = PendingIntent.getActivity(
                context,
                1002,
                dialIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            expanded.setOnClickPendingIntent(R.id.eta_call, dialPending)
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_bus)
            .setContentTitle(collapsedTitle)
            .setContentText(statusText)
            .setOngoing(!completed)
            .setOnlyAlertOnce(true)
            .setAutoCancel(completed)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setContentIntent(contentIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(collapsed)
            .setCustomBigContentView(expanded)

        if (completed) {
            // alert once on completion, then auto-clear after 10 minutes
            builder.setOnlyAlertOnce(false)
            builder.setTimeoutAfter(10 * 60 * 1000L)
        }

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

    private fun getOrCreateBitmap(): Bitmap {
        val existing = progressBitmap
        if (existing != null && !existing.isRecycled) return existing
        val created = Bitmap.createBitmap(640, 56, Bitmap.Config.ARGB_8888)
        progressBitmap = created
        return created
    }

    private fun drawProgress(bitmap: Bitmap, progressPercent: Int) {
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.TRANSPARENT, android.graphics.PorterDuff.Mode.CLEAR)

        val w = bitmap.width.toFloat()
        val h = bitmap.height.toFloat()
        val barH = 14f
        val top = (h - barH) / 2f
        val radius = barH / 2f
        val left = 8f
        val right = w - 8f
        val trackRect = RectF(left, top, right, top + barH)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#2E2E2E") }
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#35F26F") }
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#B5B5B5") }
        val busBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#1A1A1A") }
        val busBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#FFC107")
            style = Paint.Style.STROKE
            strokeWidth = 3f
        }
        val busIconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#FFC107")
            style = Paint.Style.FILL
        }

        // Track
        canvas.drawRoundRect(trackRect, radius, radius, trackPaint)

        // Fill
        val fillRight = left + (right - left) * (progressPercent / 100f)
        val fillRect = RectF(left, top, fillRight.coerceAtLeast(left + radius), top + barH)
        canvas.drawRoundRect(fillRect, radius, radius, fillPaint)

        // Destination dot (right end)
        canvas.drawCircle(right - 6f, h / 2f, 5f, dotPaint)

        // Bus marker at leading edge
        val busCx = fillRight.coerceIn(left + 18f, right - 18f)
        val busCy = h / 2f
        val busR = 16f
        canvas.drawCircle(busCx, busCy, busR, busBgPaint)
        canvas.drawCircle(busCx, busCy, busR, busBorderPaint)
        // simple bus glyph (rounded rect)
        val busRect = RectF(busCx - 8f, busCy - 7f, busCx + 8f, busCy + 7f)
        canvas.drawRoundRect(busRect, 3f, 3f, busIconPaint)
        val winPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#1A1A1A") }
        canvas.drawRect(busCx - 6f, busCy - 4f, busCx + 6f, busCy + 0f, winPaint)
    }
}
