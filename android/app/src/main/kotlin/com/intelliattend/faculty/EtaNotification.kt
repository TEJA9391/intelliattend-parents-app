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
            title
        } else {
            val eta = when {
                etaLabel == "--" -> "ETA not available yet"
                etaSubLabel.isNotBlank() -> "$etaLabel $etaSubLabel to arrival"
                else -> "$etaLabel to arrival"
            }
            "$title · $eta"
        }

        // Collapsed: compact card (status + subtitle + progress bar) that
        // fits the system height limit without clipping.
        val collapsedView = RemoteViews(context.packageName, R.layout.notification_eta_collapsed).apply {
            setTextViewText(R.id.eta_collapsed_status, statusText)
            setTextViewText(R.id.eta_collapsed_subtitle, collapsedTitle)
            setImageViewBitmap(R.id.eta_progress_image, bitmap)
        }

        // Expanded: full ETA card (green ETA, driver, call button, bar).
        val card = RemoteViews(context.packageName, R.layout.notification_eta).apply {
            setTextViewText(R.id.eta_status, statusText)
            setTextViewText(R.id.eta_subtitle, title)
            setTextViewText(R.id.eta_time, etaLabel)
            setTextViewText(R.id.eta_time_sub, etaSubLabel)
            setTextViewText(R.id.eta_caption, etaCaption.replace("\\n", " ").replace("\n", " ").trim())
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
            card.setOnClickPendingIntent(R.id.eta_call, dialPending)
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_bus)
            .setContentTitle(statusText)
            .setContentText(collapsedTitle)
            .setOngoing(!completed)
            .setOnlyAlertOnce(true)
            .setAutoCancel(completed)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setContentIntent(contentIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            // No DecoratedCustomViewStyle: our RemoteViews carry their own
            // background. Decorated style double-draws (box-inside-box).
            .setCustomContentView(collapsedView)
            .setCustomBigContentView(card)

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
        val barH = 12f
        val top = (h - barH) / 2f
        val radius = barH / 2f
        val left = 10f
        val right = w - 10f
        val trackRect = RectF(left, top, right, top + barH)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#333333") }
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#35F26F") }
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#B5B5B5") }

        // Track
        canvas.drawRoundRect(trackRect, radius, radius, trackPaint)

        // Fill (only when progress > 0)
        val fillRight = left + (right - left) * (progressPercent.coerceIn(0, 100) / 100f)
        if (progressPercent > 0) {
            val fillRect = RectF(left, top, fillRight, top + barH)
            canvas.drawRoundRect(fillRect, radius, radius, fillPaint)
        }

        // Destination dot (right end)
        canvas.drawCircle(right - 5f, h / 2f, 4f, dotPaint)

        // Bus marker: a clean filled yellow circle with a dark bus glyph.
        // At 0% it sits at the very start — small, subtle, not a stray ring.
        val busCx = if (progressPercent <= 0) left + 12f else fillRight.coerceIn(left + 12f, right - 12f)
        val busCy = h / 2f
        val busR = if (progressPercent <= 0) 11f else 13f
        val busBg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FFC107") }
        val glyph = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#1A1A1A") }
        canvas.drawCircle(busCx, busCy, busR, busBg)
        val gw = busR * 0.95f
        val gh = busR * 0.85f
        canvas.drawRoundRect(RectF(busCx - gw / 2, busCy - gh / 2, busCx + gw / 2, busCy + gh / 2), 2f, 2f, glyph)
        // two small windows
        canvas.drawRect(busCx - gw / 2 + 2f, busCy - gh / 2 + 2f, busCx - 1f, busCy - 1f, busBg)
        canvas.drawRect(busCx + 1f, busCy - gh / 2 + 2f, busCx + gw / 2 - 2f, busCy - 1f, busBg)
    }
}
