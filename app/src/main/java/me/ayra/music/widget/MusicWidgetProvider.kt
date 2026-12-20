package me.ayra.music.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import me.ayra.music.R

/**
 * Samsung Music style home screen widget: artwork, title, artist and transport controls that drive
 * the real playback session.
 */
class MusicWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val views = buildViews(context)
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_TOGGLE -> WidgetActions.toggle(context)
            ACTION_NEXT -> WidgetActions.next(context)
            ACTION_PREVIOUS -> WidgetActions.previous(context)
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val ACTION_TOGGLE = "me.ayra.music.widget.action.TOGGLE"
        const val ACTION_NEXT = "me.ayra.music.widget.action.NEXT"
        const val ACTION_PREVIOUS = "me.ayra.music.widget.action.PREVIOUS"

        private const val REQUEST_TOGGLE = 100
        private const val REQUEST_NEXT = 101
        private const val REQUEST_PREVIOUS = 102
        private const val REQUEST_OPEN = 103

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MusicWidgetProvider::class.java)
            val appWidgetIds = manager.getAppWidgetIds(component)
            if (appWidgetIds.isEmpty()) return
            val views = buildViews(context)
            appWidgetIds.forEach { appWidgetId ->
                manager.updateAppWidget(appWidgetId, views)
            }
        }

        private fun buildViews(context: Context): RemoteViews {
            val snapshot = WidgetStore.read(context)
            val views = RemoteViews(context.packageName, R.layout.widget_music)

            val title =
                if (snapshot.hasTrack && snapshot.title.isNotBlank()) {
                    snapshot.title
                } else {
                    context.getString(R.string.widget_idle_title)
                }
            val subtitle =
                when {
                    !snapshot.hasTrack -> context.getString(R.string.widget_idle_subtitle)
                    snapshot.artist.isNotBlank() -> snapshot.artist
                    else -> context.getString(R.string.widget_unknown_artist)
                }

            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_subtitle, subtitle)
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            val artwork = if (snapshot.hasTrack) WidgetStore.loadArt(context) else null
            if (artwork != null) {
                views.setImageViewBitmap(R.id.widget_art, artwork)
            } else {
                views.setImageViewResource(R.id.widget_art, R.drawable.widget_art_placeholder)
            }

            val transportVisibility = if (snapshot.hasTrack) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.widget_previous, transportVisibility)
            views.setViewVisibility(R.id.widget_next, transportVisibility)

            views.setOnClickPendingIntent(
                R.id.widget_previous,
                actionIntent(context, ACTION_PREVIOUS, REQUEST_PREVIOUS),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                actionIntent(context, ACTION_NEXT, REQUEST_NEXT),
            )
            views.setOnClickPendingIntent(
                R.id.widget_play_pause,
                actionIntent(context, ACTION_TOGGLE, REQUEST_TOGGLE),
            )

            val openIntent = openAppPendingIntent(context)
            views.setOnClickPendingIntent(R.id.widget_root, openIntent)
            views.setOnClickPendingIntent(R.id.widget_art, openIntent)
            views.setOnClickPendingIntent(R.id.widget_text, openIntent)
            return views
        }

        private fun actionIntent(context: Context, action: String, requestCode: Int): PendingIntent {
            val intent = Intent(context, MusicWidgetProvider::class.java).setAction(action)
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun openAppPendingIntent(context: Context): PendingIntent {
            val snapshot = WidgetStore.read(context)
            val intent =
                Intent(context, me.ayra.music.MainActivity::class.java)
                    .putExtra(me.ayra.music.EXTRA_OPEN_FULLSCREEN_PLAYER, snapshot.hasTrack)
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
            return PendingIntent.getActivity(
                context,
                REQUEST_OPEN,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
