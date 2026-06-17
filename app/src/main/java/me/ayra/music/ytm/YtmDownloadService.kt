package me.ayra.music.ytm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.util.AppEvents
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream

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

class YtmDownloadService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val client = OkHttpClient()
    private val jobs = mutableMapOf<String, Job>()
    private val cancelledDownloads = mutableSetOf<String>()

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
            ACTION_CANCEL -> cancelDownload(intent.getStringExtra(EXTRA_VIDEO_ID).orEmpty())
            ACTION_DOWNLOAD -> {
                val videoId = intent.getStringExtra(EXTRA_VIDEO_ID).orEmpty()
                val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { videoId }
                val artist = intent.getStringExtra(EXTRA_ARTIST).orEmpty()
                if (videoId.isNotBlank() && jobs[videoId]?.isActive != true) {
                    startDownload(videoId, title, artist)
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?) = null

    override fun onDestroy() {
        scope.cancel()
        jobs.clear()
        super.onDestroy()
    }

    private fun startDownload(
        videoId: String,
        title: String,
        artist: String,
    ) {
        val notificationId = notificationId(videoId)
        val initial = YtmDownloadProgress(videoId = videoId, title = title)
        AppEvents.ytmDownloadProgress(initial)
        startForeground(notificationId, notification(initial, indeterminate = true))
        jobs[videoId] =
            scope.launch {
                runCatching {
                    val url = YtmStreamExtractor.resolveAudioUrls(videoId).firstOrNull()
                        ?: error("Unable to resolve stream")
                    val request = Request.Builder().url(url).header("User-Agent", YtmRepository.USER_AGENT).build()
                    client.newCall(request).execute().use { response ->
                        if (!response.isSuccessful) error("HTTP ${response.code}")
                        val body = response.body
                        val total = body.contentLength()
                        val displayName = "${safeFileName(title.ifBlank { videoId })}.m4a"
                        openDownloadOutput(displayName, title, artist).use { output ->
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
                                publish(notificationId, YtmDownloadProgress(videoId, title, downloaded, total, YtmDownloadProgress.State.Completed))
                            }
                        }
                    }
                }.onFailure { error ->
                    val state =
                        if (error is CancellationException || videoId in cancelledDownloads) {
                            YtmDownloadProgress.State.Cancelled
                        } else {
                            YtmDownloadProgress.State.Failed
                        }
                    publish(notificationId, YtmDownloadProgress(videoId, title, state = state, error = error.message))
                }
                jobs.remove(videoId)
                cancelledDownloads.remove(videoId)
                stopForeground(STOP_FOREGROUND_DETACH)
                if (jobs.isEmpty()) stopSelf()
            }
    }

    private fun cancelDownload(videoId: String) {
        cancelledDownloads += videoId
        jobs.remove(videoId)?.cancel()
        AppEvents.ytmDownloadProgress(YtmDownloadProgress(videoId = videoId, title = "", state = YtmDownloadProgress.State.Cancelled))
        stopForeground(STOP_FOREGROUND_DETACH)
        if (jobs.isEmpty()) stopSelf()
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
    ) = NotificationCompat.Builder(this, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_music_note)
        .setContentTitle(progress.title.ifBlank { getString(R.string.download) })
        .setContentText(notificationText(progress))
        .setOngoing(progress.state == YtmDownloadProgress.State.Running)
        .setOnlyAlertOnce(true)
        .setProgress(
            100,
            (progress.progress * 100f).toInt().coerceIn(0, 100),
            indeterminate && progress.state == YtmDownloadProgress.State.Running,
        )
        .addAction(0, getString(R.string.cancel), cancelPendingIntent(progress.videoId))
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

    private fun openDownloadOutput(
        displayName: String,
        title: String,
        artist: String,
    ): java.io.OutputStream {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values =
                ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, displayName)
                    put(MediaStore.Downloads.MIME_TYPE, "audio/mp4")
                    put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/AyraMusic")
                    put(MediaStore.Downloads.TITLE, title)
                    put(MediaStore.Audio.Media.ARTIST, artist)
                }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: error("Unable to create download")
            contentResolver.openOutputStream(uri) ?: error("Unable to open download")
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "AyraMusic")
            dir.mkdirs()
            FileOutputStream(File(dir, displayName))
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, getString(R.string.downloads), NotificationManager.IMPORTANCE_LOW),
        )
    }

    companion object {
        private const val CHANNEL_ID = "ytm_downloads"
        private const val ACTION_DOWNLOAD = "me.ayra.music.ytm.DOWNLOAD"
        private const val ACTION_CANCEL = "me.ayra.music.ytm.CANCEL"
        private const val EXTRA_VIDEO_ID = "video_id"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_ARTIST = "artist"

        fun startDownload(
            context: Context,
            track: Track,
        ) {
            val videoId = track.uri.ytmVideoId() ?: return
            val intent =
                Intent(context, YtmDownloadService::class.java)
                    .setAction(ACTION_DOWNLOAD)
                    .putExtra(EXTRA_VIDEO_ID, videoId)
                    .putExtra(EXTRA_TITLE, track.title)
                    .putExtra(EXTRA_ARTIST, track.artist)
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
            val displayName = "${safeFileName(track.title)}.m4a"
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val projection = arrayOf(MediaStore.Downloads._ID)
                val selection =
                    "${MediaStore.Downloads.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
                val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/AyraMusic/"
                context.contentResolver
                    .query(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        projection,
                        selection,
                        arrayOf(displayName, relativePath),
                        null,
                    )?.use { cursor -> cursor.moveToFirst() } == true
            } else {
                @Suppress("DEPRECATION")
                File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "AyraMusic/$displayName").isFile
            }
        }
    }
}

fun Uri.ytmVideoId(): String? =
    if (scheme == "ytm") host.orEmpty().ifBlank { lastPathSegment.orEmpty() }.takeIf(String::isNotBlank) else null

private fun notificationId(videoId: String): Int = 4100 + (videoId.hashCode() and 0x0FFF)

private fun safeFileName(value: String): String =
    value.replace(Regex("""[\\/:*?"<>|]"""), "_").trim().ifBlank { "YouTube Music" }
