package me.ayra.music.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import kotlinx.coroutines.runBlocking
import me.ayra.music.FavoriteType
import me.ayra.music.LibraryScanner

/** Single entry point for every widget button press. */
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_TOGGLE -> WidgetActions.toggle(context)
            ACTION_NEXT -> WidgetActions.next(context)
            ACTION_PREVIOUS -> WidgetActions.previous(context)
            ACTION_SHUFFLE -> WidgetActions.toggleShuffle(context)
            ACTION_REPEAT -> WidgetActions.cycleRepeat(context)
            ACTION_FAVORITE -> toggleFavorite(context)
            ACTION_OPEN -> WidgetActions.openApp(context)
            else -> Unit
        }
    }

    private fun toggleFavorite(context: Context) {
        val appContext = context.applicationContext
        val pendingResult = goAsync()
        Thread {
            try {
                val snapshot = WidgetStore.read(appContext)
                val trackId = snapshot.trackId
                if (trackId > 0L) {
                    val target = !snapshot.isFavorite
                    runBlocking {
                        LibraryScanner(appContext).setFavoriteItem(
                            FavoriteType.Track,
                            trackId.toString(),
                            target,
                        )
                    }
                    WidgetStore.write(appContext, snapshot.copy(isFavorite = target))
                    FavoriteSync.broadcast(appContext)
                }
            } catch (error: Throwable) {
                Log.w(TAG, "Unable to toggle favourite from widget", error)
            } finally {
                WidgetRenderer.refreshAll(appContext)
                pendingResult.finish()
            }
        }.start()
    }

    companion object {
        private const val TAG = "MusicWidget"

        const val ACTION_TOGGLE = "me.ayra.music.widget.action.TOGGLE"
        const val ACTION_NEXT = "me.ayra.music.widget.action.NEXT"
        const val ACTION_PREVIOUS = "me.ayra.music.widget.action.PREVIOUS"
        const val ACTION_SHUFFLE = "me.ayra.music.widget.action.SHUFFLE"
        const val ACTION_REPEAT = "me.ayra.music.widget.action.REPEAT"
        const val ACTION_FAVORITE = "me.ayra.music.widget.action.FAVORITE"
        const val ACTION_OPEN = "me.ayra.music.widget.action.OPEN"
    }
}
