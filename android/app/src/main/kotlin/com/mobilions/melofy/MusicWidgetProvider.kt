package com.bestminders.melofy

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

class MusicWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_UPDATE_PLAYBACK = "com.bestminders.music_app.ACTION_UPDATE_PLAYBACK"
        const val EXTRA_IS_PLAYING = "is_playing"
        var isPlaying = false

        fun updatePlaybackState(context: Context, playing: Boolean) {
            isPlaying = playing
            MusicWidgetService.updatePlayback(context, playing)
        }
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId, playing = isPlaying)
        }
        if (isPlaying) {
            MusicWidgetService.updatePlayback(context, true)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_UPDATE_PLAYBACK ||
            intent.action == AppWidgetManager.ACTION_APPWIDGET_UPDATE) {
            if (intent.hasExtra(EXTRA_IS_PLAYING)) {
                isPlaying = intent.getBooleanExtra(EXTRA_IS_PLAYING, false)
            }
            MusicWidgetService.updatePlayback(context, isPlaying)
        }
    }

    private fun updateWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, playing: Boolean) {
        val views = RemoteViews(context.packageName, R.layout.music_app_widget)
        views.setImageViewResource(R.id.widget_logo_image, R.mipmap.ic_launcher)
        views.setViewVisibility(
            R.id.widget_waves,
            if (playing) View.VISIBLE else View.GONE
        )
        if (playing) {
            views.setImageViewResource(R.id.widget_waves, R.drawable.ic_widget_equalizer_frame1)
        }

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_container, pendingIntent)
        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        MusicWidgetService.updatePlayback(context, false)
    }
}
