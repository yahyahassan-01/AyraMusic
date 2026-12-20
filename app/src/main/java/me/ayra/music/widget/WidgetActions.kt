package me.ayra.music.widget

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import me.ayra.music.EXTRA_OPEN_FULLSCREEN_PLAYER
import me.ayra.music.MainActivity
import me.ayra.music.MusicPlaybackService

/** Sends widget button presses to the real playback session. */
object WidgetActions {
    private const val TAG = "MusicWidget"
    private val mainHandler = Handler(Looper.getMainLooper())

    fun toggle(context: Context) {
        withController(context) { controller, appContext ->
            if (controller.mediaItemCount == 0) {
                openApp(appContext)
            } else if (controller.isPlaying) {
                controller.pause()
            } else {
                controller.play()
            }
        }
    }

    fun next(context: Context) {
        withController(context) { controller, appContext ->
            if (controller.mediaItemCount == 0) openApp(appContext) else controller.seekToNext()
        }
    }

    fun previous(context: Context) {
        withController(context) { controller, appContext ->
            if (controller.mediaItemCount == 0) openApp(appContext) else controller.seekToPrevious()
        }
    }

    fun toggleShuffle(context: Context) {
        withController(context) { controller, appContext ->
            if (controller.mediaItemCount == 0) {
                openApp(appContext)
            } else {
                controller.shuffleModeEnabled = !controller.shuffleModeEnabled
            }
        }
    }

    fun cycleRepeat(context: Context) {
        withController(context) { controller, appContext ->
            if (controller.mediaItemCount == 0) {
                openApp(appContext)
            } else {
                controller.repeatMode =
                    when (controller.repeatMode) {
                        Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
                        Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
                        else -> Player.REPEAT_MODE_OFF
                    }
            }
        }
    }

    fun openApp(context: Context) {
        val snapshot = WidgetStore.read(context)
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_OPEN_FULLSCREEN_PLAYER, snapshot.hasTrack)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
        runCatching { context.startActivity(intent) }
            .onFailure { error -> Log.w(TAG, "Unable to open player", error) }
    }

    private fun withController(context: Context, block: (MediaController, Context) -> Unit) {
        val appContext = context.applicationContext
        val token =
            SessionToken(appContext, ComponentName(appContext, MusicPlaybackService::class.java))
        val future = MediaController.Builder(appContext, token).buildAsync()
        future.addListener(
            {
                val controller = runCatching { future.get() }.getOrNull()
                if (controller == null) {
                    Log.w(TAG, "Playback session unavailable")
                    openApp(appContext)
                    return@addListener
                }
                runCatching { block(controller, appContext) }
                    .onFailure { error -> Log.w(TAG, "Widget action failed", error) }
                mainHandler.postDelayed({ runCatching { controller.release() } }, 2_000L)
                mainHandler.postDelayed({ WidgetRenderer.refreshAll(appContext) }, 500L)
            },
            ContextCompat.getMainExecutor(appContext),
        )
    }
}
