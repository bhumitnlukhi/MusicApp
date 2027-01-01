package com.bestminders.melofy

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

class MusicWidgetProvider : AppWidgetProvider() {

    companion object {
        var isPlaying = false
        // Unknown until the first report, so a stale widget is redrawn once.
        private var reported: Boolean? = null

        fun updatePlaybackState(context: Context, playing: Boolean) {
            // Dart reports every player state change, redraw only on a switch.
            if (reported == playing) return
            reported = playing
            isPlaying = playing
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, MusicWidgetProvider::class.java)
            )
            MusicWidgetProvider().onUpdate(context, manager, ids)
        }
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId, playing = isPlaying)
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
            views.setImageViewResource(R.id.widget_waves, R.drawable.ic_widget_playing)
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
}
