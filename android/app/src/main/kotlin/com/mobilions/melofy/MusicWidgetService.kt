package com.bestminders.melofy

import android.app.PendingIntent
import android.app.Service
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.view.View
import android.widget.RemoteViews

class MusicWidgetService : Service() {

    companion object {
        const val ACTION_START_ANIMATION = "com.bestminders.music_app.ACTION_START_ANIMATION"
        const val ACTION_STOP_ANIMATION = "com.bestminders.music_app.ACTION_STOP_ANIMATION"

        private val frames = intArrayOf(
            R.drawable.ic_widget_equalizer_frame1,
            R.drawable.ic_widget_equalizer_frame2,
            R.drawable.ic_widget_equalizer_frame3,
            R.drawable.ic_widget_equalizer_frame4,
            R.drawable.ic_widget_equalizer_frame5,
            R.drawable.ic_widget_equalizer_frame6
        )

        fun updatePlayback(context: Context, isPlaying: Boolean) {
            val intent = Intent(context, MusicWidgetService::class.java).apply {
                action = if (isPlaying) ACTION_START_ANIMATION else ACTION_STOP_ANIMATION
            }
            try {
                context.startService(intent)
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var currentFrameIndex = 0
    private var isAnimating = false

    private val animationRunnable = object : Runnable {
        override fun run() {
            if (!isAnimating) return
            updateWidgetFrame(frames[currentFrameIndex], showWaves = true)
            currentFrameIndex = (currentFrameIndex + 1) % frames.size
            handler.postDelayed(this, 180)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START_ANIMATION -> {
                if (!isAnimating) {
                    isAnimating = true
                    handler.removeCallbacks(animationRunnable)
                    handler.post(animationRunnable)
                }
            }
            ACTION_STOP_ANIMATION -> {
                stopWidgetAnimation()
            }
            else -> {
                stopWidgetAnimation()
            }
        }
        return START_NOT_STICKY
    }

    private fun stopWidgetAnimation() {
        isAnimating = false
        handler.removeCallbacks(animationRunnable)
        updateWidgetFrame(0, showWaves = false)
        stopSelf()
    }

    private fun updateWidgetFrame(imageResId: Int, showWaves: Boolean = true) {
        val appWidgetManager = AppWidgetManager.getInstance(this)
        val componentName = ComponentName(this, MusicWidgetProvider::class.java)
        val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)

        if (appWidgetIds.isEmpty()) {
            if (isAnimating) {
                isAnimating = false
                handler.removeCallbacks(animationRunnable)
                stopSelf()
            }
            return
        }

        val views = RemoteViews(packageName, R.layout.music_app_widget)
        views.setImageViewResource(R.id.widget_logo_image, R.mipmap.ic_launcher)
        views.setViewVisibility(R.id.widget_waves, if (showWaves) View.VISIBLE else View.GONE)
        if (showWaves) {
            views.setImageViewResource(R.id.widget_waves, imageResId)
        }

        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_container, pendingIntent)

        for (appWidgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        isAnimating = false
        handler.removeCallbacks(animationRunnable)
        super.onDestroy()
    }
}
