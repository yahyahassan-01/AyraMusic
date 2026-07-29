package me.ayra.music.ytm

import aman.taglib.TagLib
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Parcelable
import android.provider.MediaStore
import android.util.Log
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.util.AppEvents
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap

data class YtmDownloadProgress(
    val videoId: String,
    val title: String,
    val downloadedBytes: Long = 0L,
    val totalBytes: Long = -1L,
    val state: State = State.Running,
    val error: String? = null,
) {
    val progress: Float
        get() = if (totalBytes > 0L) downloadedBytes.toFloat() / totalBytes.toFloat() else 0f

    enum class State {
        Running,
        Completed,
        Cancelled,
        Failed,
    }
}

enum class TagField(
    val key: String,
) {
    TITLE("TITLE"),
    ARTIST("ARTIST"),
    ALBUM("ALBUM"),
    ALBUM_ARTIST("ALBUMARTIST"),
    TRACK("TRACKNUMBER"),
    DISC("DISCNUMBER"),
    DATE("DATE"),
    YEAR("YEAR"),
    GENRE("GENRE"),
    COMMENT("COMMENT"),
    LYRICS("LYRICS"),
    COMPOSER("COMPOSER"),
    COPYRIGHT("COPYRIGHT"),
    BPM("BPM"),
}

private data class DownloadTask(
    val job: Job,
    val call: okhttp3.Call?,
    val cacheFile: File?,
)

class YtmDownloadService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val client = OkHttpClient()
    private val downloads = ConcurrentHashMap<String, DownloadTask>()

    companion object {
        private const val TAG = "YtmDownloadService"
        private const val CHANNEL_ID = "ytm_downloads"
        private const val ACTION_DOWNLOAD = "me.ayra.music.ytm.DOWNLOAD"
        private const val ACTION_CANCEL = "me.ayra.music.ytm.CANCEL"
        private const val EXTRA_VIDEO_ID = "video_id"
        private const val EXTRA_METADATA = "metadata"
        private const val EXTRA_ALBUM_ART_URL = "album_art_url"

        fun startDownload(
            context: Context,
            track: Track,
            metadata: AudioMetadata,
            albumArtUrl: String = "",
        ) {
            val videoId = track.uri.ytmVideoId() ?: return
            val intent =
                Intent(context, YtmDownloadService::class.java)
                    .setAction(ACTION_DOWNLOAD)
                    .putExtra(EXTRA_VIDEO_ID, videoId)
                    .putExtra(EXTRA_METADATA, metadata)
                    .putExtra(EXTRA_ALBUM_ART_URL, albumArtUrl)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun cancel(
            context: Context,
            videoId: String,
        ) {
            context.startService(
                Intent(context, YtmDownloadService::class.java)
                    .setAction(ACTION_CANCEL)
                    .putExtra(EXTRA_VIDEO_ID, videoId),
            )
        }

        fun isDownloaded(
            context: Context,
            track: Track,
        ): Boolean {
            if (track.uri.ytmVideoId() == null) return false
            val displayName = safeFileName(track.title)
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val projection = arrayOf(MediaStore.Downloads._ID)
                val selection =
                    "${MediaStore.Downloads.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
                val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/AyraMusic/"
                audioExtension
                    .map {
                        context.contentResolver
                            .query(
                                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                                projection,
                                selection,
                                arrayOf("$displayName.$it", relativePath),
                                null,
                            )?.use { cursor -> cursor.moveToFirst() } == true
                    }.any { it }
            } else {
                @Suppress("DEPRECATION")
                File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "AyraMusic/$displayName",
                ).isFile
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        when (intent?.action) {
            ACTION_CANCEL -> {
                cancelDownload(intent.getStringExtra(EXTRA_VIDEO_ID).orEmpty())
            }

            ACTION_DOWNLOAD -> {
                val videoId = intent.getStringExtra(EXTRA_VIDEO_ID).orEmpty()
                val metadata = intent.getParcelableExtra<Parcelable>(EXTRA_METADATA) as? AudioMetadata
                val albumArtUrl = intent.getStringExtra(EXTRA_ALBUM_ART_URL).orEmpty()
                if (videoId.isNotBlank() && metadata != null && downloads[videoId]?.job?.isActive != true) {
                    startDownload(videoId, metadata, albumArtUrl)
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?) = null

    override fun onDestroy() {
        scope.cancel()
        downloads.values.forEach { task ->
            task.call?.cancel()
            task.cacheFile?.delete()
        }
        downloads.clear()
        super.onDestroy()
    }

    private fun startDownload(
        videoId: String,
        metadata: AudioMetadata,
        albumArtUrl: String,
    ) {
        val title = metadata.title.orEmpty().ifBlank { videoId }
        val notificationId = notificationId(videoId)
        val initial = YtmDownloadProgress(videoId = videoId, title = title)
        AppEvents.ytmDownloadProgress(initial)
        startForeground(notificationId, notification(initial, indeterminate = true))

        // Create a placeholder DownloadTask so cancelDownload can find it
        downloads[videoId] = DownloadTask(job = Job(), call = null, cacheFile = null)

        val job =
            scope.launch {
                var cacheFile: File? = null
                try {
                    val streamUrls = YtmStreamExtractor.resolveAudioUrls(videoId)

                    // Step 1: Resolve stream
                    val stream =
                        streamUrls
                            .firstOrNull {
                                it.mime.contains("audio/mp4")
                            } ?: error("No stream url found, try again later")

                    // Detect extension from URL or content type
                    val extension = detectAudioExtension(stream)
                    val displayName = "${safeFileName(title)}.$extension"

                    // Step 2: Download audio to cache
                    cacheFile = downloadToCache(videoId, stream.url, displayName, title, notificationId)

                    // Step 3: Download thumbnail
                    var thumbnailFile: File? = null
                    if (albumArtUrl.isNotBlank()) {
                        thumbnailFile = downloadThumbnail(videoId, albumArtUrl)
                    }

                    // Step 4: Write metadata to cached file
                    writeMetadata(cacheFile, metadata, thumbnailFile)

                    // Step 5: Move to final location and scan MediaStore
                    val finalFile = moveToDownloads(cacheFile, displayName, metadata)
                    scanMediaStore(finalFile)

                    // Step 6: Rescan library to pick up the new file
                    AppEvents.rescanLibrary(Unit)

                    publish(notificationId, YtmDownloadProgress(videoId, title, state = YtmDownloadProgress.State.Completed))
                } catch (error: Exception) {
                    val state =
                        if (error is CancellationException) {
                            YtmDownloadProgress.State.Cancelled
                        } else {
                            YtmDownloadProgress.State.Failed
                        }
                    error.message?.let { Log.e(TAG, it) }
                    publish(notificationId, YtmDownloadProgress(videoId, title, state = state, error = error.message))
                } finally {
                    downloads.remove(videoId)
                    cacheFile?.delete()
                    stopForeground(STOP_FOREGROUND_DETACH)
                    if (downloads.isEmpty()) stopSelf()
                }
            }
        // Update the DownloadTask with the actual job
        downloads[videoId]?.let { task ->
            downloads[videoId] = task.copy(job = job)
        }
    }

    private fun downloadToCache(
        videoId: String,
        url: String,
        displayName: String,
        title: String,
        notificationId: Int,
    ): File {
        val request =
            Request
                .Builder()
                .url(url)
                .header("User-Agent", YtmRepository.USER_AGENT)
                .build()
        val call = client.newCall(request)
        // Update the DownloadTask with the call
        downloads[videoId]?.let { task ->
            downloads[videoId] = task.copy(call = call)
        }
        call.execute().use { response ->
            if (!response.isSuccessful) error("HTTP ${response.code}")
            val body = response.body
            val total = body.contentLength()
            val cacheFile = File(cacheDir, displayName)
            FileOutputStream(cacheFile).use { output ->
                body.byteStream().use { input ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var downloaded = 0L
                    var lastNotify = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read == -1) break
                        output.write(buffer, 0, read)
                        downloaded += read
                        val now = System.currentTimeMillis()
                        if (now - lastNotify > 400L) {
                            lastNotify = now
                            publish(notificationId, YtmDownloadProgress(videoId, title, downloaded, total))
                        }
                    }
                }
            }
            return cacheFile
        }
    }

    private fun moveToDownloads(
        cacheFile: File,
        displayName: String,
        metadata: AudioMetadata,
    ): Uri {
        val mimeType =
            when {
                displayName.endsWith(".m4a", true) -> "audio/mp4"
                displayName.endsWith(".webm", true) || displayName.endsWith(".opus", true) -> "audio/webm"
                displayName.endsWith(".mp3", true) -> "audio/mpeg"
                displayName.endsWith(".ogg", true) -> "audio/ogg"
                displayName.endsWith(".flac", true) -> "audio/flac"
                displayName.endsWith(".wav", true) -> "audio/wav"
                else -> "audio/webm"
            }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values =
                ContentValues()
                    .apply {
                        put(MediaStore.Audio.Media.DISPLAY_NAME, displayName)
                        put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
                        put(
                            MediaStore.Audio.Media.RELATIVE_PATH,
                            "${Environment.DIRECTORY_MUSIC}/AyraMusic",
                        )
                        put(MediaStore.Audio.Media.IS_PENDING, 1)
                    }
            val uri =
                contentResolver.insert(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    values,
                ) ?: error("Unable to create download")
            contentResolver.openOutputStream(uri)?.use { output ->
                cacheFile.inputStream().use { input ->
                    input.copyTo(output)
                }
            } ?: error("Unable to open output stream")
            cacheFile.delete()
            ContentValues()
                .apply {
                    put(MediaStore.Audio.Media.IS_PENDING, 0)
                }.also {
                    contentResolver.update(uri, it, null, null)
                }
            uri
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "AyraMusic")
            dir.mkdirs()
            val destFile = File(dir, displayName)
            cacheFile.copyTo(destFile, overwrite = true)
            cacheFile.delete()
            Uri.fromFile(destFile)
        }
    }

    private fun downloadThumbnail(
        videoId: String,
        albumArtUrl: String,
    ): File? {
        return try {
            val request =
                Request
                    .Builder()
                    .url(albumArtUrl)
                    .header("User-Agent", YtmRepository.USER_AGENT)
                    .build()
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) return null
                val body = response.body ?: return null
                val thumbnailFile = File(cacheDir, "thumb_$videoId.jpg")
                FileOutputStream(thumbnailFile).use { output ->
                    body.byteStream().use { input ->
                        input.copyTo(output)
                    }
                }
                thumbnailFile
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to download thumbnail for $videoId", e)
            null
        }
    }

    private fun writeMetadata(
        audioFile: File,
        metadata: AudioMetadata,
        thumbnailFile: File?,
    ) {
        try {
            val meta = HashMap<String, String>()
            metadata.title?.takeIf { it.isNotBlank() }?.let { meta[TagField.TITLE.key] = it }
            metadata.artist?.takeIf { it.isNotBlank() }?.let { meta[TagField.ARTIST.key] = it }
            metadata.album?.takeIf { it.isNotBlank() }?.let { meta[TagField.ALBUM.key] = it }
            metadata.albumArtist?.takeIf { it.isNotBlank() }?.let { meta[TagField.ALBUM_ARTIST.key] = it }
            metadata.track?.let { meta[TagField.TRACK.key] = it.toString() }
            metadata.disc?.let { meta[TagField.DISC.key] = it.toString() }
            metadata.year?.let { meta[TagField.YEAR.key] = it.toString() }
            metadata.genre?.takeIf { it.isNotBlank() }?.let { meta[TagField.GENRE.key] = it }
            metadata.comment?.takeIf { it.isNotBlank() }?.let { meta[TagField.COMMENT.key] = it }
            metadata.composer?.takeIf { it.isNotBlank() }?.let { meta[TagField.COMPOSER.key] = it }

            TagLib.setMetadata(audioFile.absolutePath, meta)

            val retriever = MediaMetadataRetriever()
            retriever.setDataSource(audioFile.absolutePath)

            // Add album art if thumbnail was downloaded
            if (thumbnailFile != null && thumbnailFile.exists()) {
                val pictureData = thumbnailFile.readBytes()
                TagLib.setArtwork(audioFile.absolutePath, pictureData, "image/jpeg", "Album cover")
                thumbnailFile.delete()
            } else {
                Log.e(TAG, "Failed to find thumbnail for $audioFile")
            }

            Log.d(TAG, "Metadata written to ${audioFile.name}")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to write metadata to ${audioFile.name}", e)
        }
    }

    private fun scanMediaStore(uri: Uri) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                return
            }

            MediaScannerConnection.scanFile(
                this,
                arrayOf(requireNotNull(uri.path)),
                arrayOf("audio/mp4"),
                null,
            )
            Log.d(TAG, "MediaStore scan initiated for $uri")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to scan MediaStore for $uri", e)
        }
    }

    private fun cancelDownload(videoId: String) {
        downloads.remove(videoId)?.let { task ->
            task.call?.cancel()
            task.job.cancel()
            task.cacheFile?.delete()
        }
        AppEvents.ytmDownloadProgress(YtmDownloadProgress(videoId = videoId, title = "", state = YtmDownloadProgress.State.Cancelled))
        // Dismiss the notification
        val manager = getSystemService(NotificationManager::class.java)
        manager.cancel(notificationId(videoId))
        stopForeground(STOP_FOREGROUND_DETACH)
        if (downloads.isEmpty()) stopSelf()
    }

    private fun publish(
        notificationId: Int,
        progress: YtmDownloadProgress,
    ) {
        AppEvents.ytmDownloadProgress(progress)
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(notificationId, notification(progress, indeterminate = progress.totalBytes <= 0L))
    }

    private fun notification(
        progress: YtmDownloadProgress,
        indeterminate: Boolean,
    ) = NotificationCompat
        .Builder(this, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_music_note)
        .setContentTitle(progress.title.ifBlank { getString(R.string.download) })
        .setContentText(notificationText(progress))
        .setOngoing(progress.state == YtmDownloadProgress.State.Running)
        .setOnlyAlertOnce(true)
        .setProgress(
            100,
            (progress.progress * 100f).toInt().coerceIn(0, 100),
            indeterminate && progress.state == YtmDownloadProgress.State.Running,
        ).addAction(0, getString(R.string.cancel), cancelPendingIntent(progress.videoId))
        .build()

    private fun notificationText(progress: YtmDownloadProgress): String =
        when (progress.state) {
            YtmDownloadProgress.State.Running -> getString(R.string.downloading)
            YtmDownloadProgress.State.Completed -> getString(R.string.download_complete)
            YtmDownloadProgress.State.Cancelled -> getString(R.string.download_cancelled)
            YtmDownloadProgress.State.Failed -> progress.error ?: getString(R.string.download_failed)
        }

    private fun cancelPendingIntent(videoId: String): PendingIntent =
        PendingIntent.getService(
            this,
            videoId.hashCode(),
            Intent(this, YtmDownloadService::class.java)
                .setAction(ACTION_CANCEL)
                .putExtra(EXTRA_VIDEO_ID, videoId),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, getString(R.string.downloads), NotificationManager.IMPORTANCE_LOW),
        )
    }
}

fun Uri.ytmVideoId(): String? =
    if (scheme == "ytm") host.orEmpty().ifBlank { lastPathSegment.orEmpty() }.takeIf(String::isNotBlank) else null

private fun notificationId(videoId: String): Int = 4100 + (videoId.hashCode() and 0x0FFF)

private fun safeFileName(value: String): String = value.replace(Regex("""[\\/:*?"<>|]"""), "_").trim().ifBlank { "YouTube Music" }

private val audioExtension = listOf("m4a", "mp3", "webm", "opus", "ogg", "flac", "wav", "aac")

private fun detectAudioExtension(stream: AudioStream): String =
    when {
        stream.mime.contains("audio/mp4") || stream.mime.contains("audio/m4a") -> "m4a"
        stream.mime.contains("audio/webm") || stream.mime.contains("audio/opus") -> "webm"
        stream.mime.contains("audio/mpeg") -> "mp3"
        else -> "m4a"
    }
