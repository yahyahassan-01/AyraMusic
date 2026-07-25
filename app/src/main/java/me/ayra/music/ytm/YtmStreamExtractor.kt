package me.ayra.music.ytm

import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.core.net.toUri
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.ResolvingDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import me.ayra.music.util.AppEvents
import java.io.IOException

object YtmStreamExtractor {
    private const val TAG = "YtmStreamExtractor"
    private val lock = Any()
    private var appContext: Context? = null

    fun init(context: Context) {
        appContext = context.applicationContext
    }

    fun resolveAudioUrls(videoId: String): List<AudioStream> {
        val ctx = appContext ?: return emptyList()
        val cookie = YtmAccountRepository(ctx).getSelectedAccount()?.cookie.orEmpty()
        return resolveAudioUrls(videoId, cookie)
    }

    fun resolveAudioUrls(
        videoId: String,
        cookie: String,
    ): List<AudioStream> =
        synchronized(lock) {
            val ctx = appContext
            if (ctx == null) {
                Log.e(TAG, "resolveAudioUrls() no context")
                return@synchronized emptyList()
            }
            val repo = YtmRepository(ctx)
            try {
                val playerResponse =
                    runBlocking {
                        repo.player(videoId, cookie).getOrElse { e ->
                            Log.e(TAG, "player() failed for $videoId", e)
                            return@runBlocking null
                        }
                    } ?: return@synchronized emptyList()
                playerResponse.videoDetails?.let { details ->
                    AppEvents.ytmPlaybackMetadata(
                        YtmPlaybackMetadata(
                            videoId = details.videoId.ifBlank { videoId },
                            title = details.title,
                            artist = details.author,
                            durationMs = details.lengthSeconds?.toLongOrNull()?.times(1000L) ?: 0L,
                            thumbnailUrl = details.thumbnailUrl,
                        ),
                    )
                }
                val urls =
                    runBlocking {
                        repo.resolveAudioUrlsForVideo(playerResponse, videoId)
                    }
                Log.d(TAG, "resolveAudioUrls() videoId=$videoId found ${urls.size} URLs")

                // Report playback history if enabled
                val prefs = ctx.getSharedPreferences("ytm_prefs", android.content.Context.MODE_PRIVATE)
                if (prefs.getBoolean("ytm_send_history_feedback", true) && cookie.isNotBlank()) {
                    val durationMs =
                        playerResponse.videoDetails
                            ?.lengthSeconds
                            ?.toLongOrNull()
                            ?.times(1000L) ?: 0L
                    CoroutineScope(Dispatchers.IO).launch {
                        repo.reportPlaybackHistory(videoId, cookie, durationMs, playerResponse.playbackTracking)
                    }
                }

                urls
            } catch (e: Exception) {
                Log.e(TAG, "resolveAudioUrls() failed for $videoId", e)
                emptyList()
            }
        }
}

@UnstableApi
fun createYtmMediaSourceFactory(context: Context): MediaSource.Factory {
    val appContext = context.applicationContext
    YtmStreamExtractor.init(appContext)
    YtmStreamCache.cleanupExpired(appContext)
    val base = DefaultDataSource.Factory(appContext)
    val resolving =
        ResolvingDataSource.Factory(base) { dataSpec ->
            if (dataSpec.uri.scheme != "ytm") {
                dataSpec
            } else {
                val videoId =
                    dataSpec.uri.host
                        .orEmpty()
                        .ifBlank { dataSpec.uri.lastPathSegment.orEmpty() }
                val cookie = YtmAccountRepository(appContext).getSelectedAccount()?.cookie.orEmpty()
                val urls =
                    YtmStreamExtractor
                        .resolveAudioUrls(videoId, cookie)
                        .takeIf(List<AudioStream>::isNotEmpty)
                        ?: throw IOException("Unable to resolve YouTube Music stream for $videoId")
                Log.d("YtmStreamExtractor", "resolved ${urls.size} URLs for $videoId")
                dataSpec.withUri(urls.first().url.toUri())
            }
        }
    val cacheFactory =
        CacheDataSource
            .Factory()
            .setCache(YtmStreamCache.get(appContext))
            .setUpstreamDataSourceFactory(RetryingDataSource.Factory(resolving, base))
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
    return DefaultMediaSourceFactory(appContext)
        .setDataSourceFactory(cacheFactory)
}

@UnstableApi
private class RetryingDataSource(
    private val resolvingFactory: DataSource.Factory,
    private val baseFactory: DataSource.Factory,
) : DataSource {
    private var currentSource: DataSource = resolvingFactory.createDataSource()

    class Factory(
        private val resolvingFactory: DataSource.Factory,
        private val baseFactory: DataSource.Factory,
    ) : DataSource.Factory {
        override fun createDataSource(): DataSource = RetryingDataSource(resolvingFactory, baseFactory)
    }

    override fun addTransferListener(transferListener: androidx.media3.datasource.TransferListener) {}

    override fun open(dataSpec: DataSpec): Long =
        try {
            currentSource = resolvingFactory.createDataSource()
            currentSource.open(dataSpec)
        } catch (e: HttpDataSource.InvalidResponseCodeException) {
            if (e.responseCode != 403) throw e
            val failedUrl = currentSource.uri?.toString() ?: throw e
            val videoId =
                dataSpec.uri.host
                    .orEmpty()
                    .ifBlank { dataSpec.uri.lastPathSegment.orEmpty() }
            if (videoId.isBlank()) throw IOException("No video ID to retry for $failedUrl")
            retryWithBase(videoId, failedUrl)
        }

    private fun retryWithBase(
        videoId: String,
        failedUrl: String,
    ): Long {
        val urls =
            YtmStreamExtractor
                .resolveAudioUrls(videoId)
                .drop(1)
        if (urls.isEmpty()) throw IOException("No alternative URLs for $failedUrl")

        var lastException: IOException? = null
        for (url in urls) {
            try {
                currentSource = baseFactory.createDataSource()
                return currentSource.open(DataSpec(url.url.toUri()))
            } catch (e: HttpDataSource.InvalidResponseCodeException) {
                lastException = e
                if (e.responseCode == 403) continue
                throw e
            }
        }
        throw lastException ?: IOException("All alternative URLs failed for $failedUrl")
    }

    override fun read(
        buffer: ByteArray,
        offset: Int,
        length: Int,
    ): Int = currentSource.read(buffer, offset, length)

    override fun getUri(): Uri? = currentSource.uri

    override fun close() {
        currentSource.close()
    }
}
