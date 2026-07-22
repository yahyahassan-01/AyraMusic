package me.ayra.music.ytm

import kotlinx.serialization.Serializable

@Serializable
data class PlayerResponse(
    val playabilityStatus: PlayabilityStatus?,
    val streamingData: StreamingData?,
    val videoDetails: VideoDetails?,
    val playbackTracking: PlaybackTracking?,
) {
    @Serializable
    data class PlayabilityStatus(
        val status: String?,
        val reason: String?,
    )

    @Serializable
    data class StreamingData(
        val adaptiveFormats: List<Format>,
        val expiresInSeconds: String? = null,
    ) {
        @Serializable
        data class Format(
            val itag: Int,
            val url: String? = null,
            val mimeType: String,
            val bitrate: Int,
            val width: Int? = null,
            val height: Int? = null,
            val contentLength: Long? = null,
            val quality: String? = null,
            val fps: Int? = null,
            val qualityLabel: String? = null,
            val averageBitrate: Int? = null,
            val audioQuality: String? = null,
            val approxDurationMs: String? = null,
            val audioSampleRate: String? = null,
            val audioChannels: Int? = null,
        ) {
            val isAudio: Boolean
                get() = width == null
        }
    }

    @Serializable
    data class VideoDetails(
        val videoId: String,
        val title: String? = null,
        val author: String? = null,
        val lengthSeconds: String? = null,
        val thumbnailUrl: String? = null,
    )

    @Serializable
    data class PlaybackTracking(
        val videostatsPlaybackUrl: UrlHolder? = null,
        val videostatsWatchtimeUrl: UrlHolder? = null,
        val atrUrl: UrlHolder? = null,
    ) {
        @Serializable
        data class UrlHolder(
            val baseUrl: String? = null,
        )
    }
}
