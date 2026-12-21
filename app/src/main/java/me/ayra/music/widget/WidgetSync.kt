package me.ayra.music.widget

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.Player
import kotlinx.coroutines.runBlocking
import me.ayra.music.data.LibraryDatabase
import java.util.concurrent.Executors

/**
 * Mirrors the playback session into [WidgetStore] and refreshes the home screen widgets whenever the
 * player reports a change. Attached once to the session player in MusicPlaybackService.
 */
object WidgetSync {
    private val worker = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "ayra-widget-sync")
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
        val mediaId = mediaItem?.mediaId.orEmpty()
        val trackId = mediaId.toLongOrNull() ?: 0L
        val hasTrack = mediaItem != null
        val title = metadata?.title?.toString().orEmpty()
        val artist = (metadata?.artist ?: metadata?.albumArtist)?.toString().orEmpty()
        val isPlaying = player.isPlaying
        val shuffle = player.shuffleModeEnabled
        val repeat = player.repeatMode
        val artworkUri = metadata?.artworkUri
        val artworkData = metadata?.artworkData

        worker.execute {
            runCatching {
                val previous = WidgetStore.read(appContext)
                val favorite = if (hasTrack && trackId > 0L) isFavorite(appContext, trackId) else false
                val artworkChanged =
                    previous.mediaId != mediaId || !WidgetStore.artFile(appContext).exists()
                var baseColor = previous.baseColor
                if (artworkChanged) {
                    val art =
                        if (hasTrack) {
                            WidgetArt.loadSquare(appContext, artworkUri, artworkData)
                        } else {
                            null
                        }
                    WidgetStore.saveArt(appContext, art)
                    WidgetStore.saveBackdrop(
                        appContext,
                        art?.let { WidgetArt.blurredBackdrop(it, 200) },
                    )
                    baseColor = art?.let { WidgetArt.dominantColor(it) } ?: 0
                }
                val snapshot =
                    WidgetSnapshot(
                        hasTrack = hasTrack,
                        title = title,
                        artist = artist,
                        isPlaying = isPlaying,
                        mediaId = mediaId,
                        trackId = trackId,
                        isFavorite = favorite,
                        shuffleEnabled = shuffle,
                        repeatMode = repeat,
                        baseColor = baseColor,
                    )
                if (snapshot == previous) return@execute
                WidgetStore.write(appContext, snapshot)
                mainHandler.post { WidgetRenderer.refreshAll(appContext) }
            }
        }
    }

    fun isFavorite(context: Context, trackId: Long): Boolean =
        runCatching {
            val dao = LibraryDatabase.get(context).libraryDao()
            val ids = runBlocking { dao.loadFavoriteIds() }.toMutableSet()
            ids +=
                runBlocking { dao.loadFavoriteItems() }
                    .filter { it.type == "track" }
                    .mapNotNull { it.key.toLongOrNull() }
            trackId in ids
        }.getOrDefault(false)
}
