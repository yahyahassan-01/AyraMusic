package me.ayra.music.widget

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.Player
import java.util.concurrent.Executors

/**
 * Mirrors the playback session into [WidgetStore] and refreshes the home screen widgets whenever the
 * player reports a change. Attached once to the session player in MusicPlaybackService.
 */
object WidgetSync {
    private val artworkExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "ayra-widget-art")
    }
    private val mainHandler = Handler(Looper.getMainLooper())

    fun attach(context: Context, player: Player) {
        val appContext = context.applicationContext
        player.addListener(
            object : Player.Listener {
                override fun onEvents(player: Player, events: Player.Events) {
                    sync(appContext, player)
                }
            },
        )
        sync(appContext, player)
    }

    fun sync(context: Context, player: Player) {
        val appContext = context.applicationContext
        val mediaItem = player.currentMediaItem
        val metadata = mediaItem?.mediaMetadata
        val snapshot =
            WidgetSnapshot(
                hasTrack = mediaItem != null,
                title = metadata?.title?.toString().orEmpty(),
                artist = (metadata?.artist ?: metadata?.albumArtist)?.toString().orEmpty(),
                isPlaying = player.isPlaying,
                mediaId = mediaItem?.mediaId.orEmpty(),
            )

        val previous = WidgetStore.read(appContext)
        if (previous == snapshot) return
        WidgetStore.write(appContext, snapshot)

        val artworkChanged =
            previous.mediaId != snapshot.mediaId || !WidgetStore.artFile(appContext).exists()
        if (artworkChanged) {
            val artworkUri = metadata?.artworkUri
            val artworkData = metadata?.artworkData
            val hasTrack = snapshot.hasTrack
            artworkExecutor.execute {
                val bitmap =
                    if (hasTrack) {
                        WidgetArt.load(appContext, artworkUri, artworkData)
                    } else {
                        null
                    }
                WidgetStore.saveArt(appContext, bitmap)
                mainHandler.post { MusicWidgetProvider.refreshAll(appContext) }
            }
        }

        MusicWidgetProvider.refreshAll(appContext)
    }
}
