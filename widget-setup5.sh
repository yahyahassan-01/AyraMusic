#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetStore.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetStore.kt <<'AYRA_UHCZRGRDKY'
package me.ayra.music.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import java.io.File

/**
 * Playback state that the home screen widgets render. The playback service keeps this in sync, so a
 * widget can still draw the last known track when the app process was restarted by the launcher.
 */
data class WidgetSnapshot(
    val hasTrack: Boolean,
    val title: String,
    val artist: String,
    val isPlaying: Boolean,
    val mediaId: String,
    val trackId: Long,
    val isFavorite: Boolean,
    val shuffleEnabled: Boolean,
    val repeatMode: Int,
    val baseColor: Int,
) {
    companion object {
        val EMPTY =
            WidgetSnapshot(
                hasTrack = false,
                title = "",
                artist = "",
                isPlaying = false,
                mediaId = "",
                trackId = 0L,
                isFavorite = false,
                shuffleEnabled = false,
                repeatMode = 0,
                baseColor = 0,
            )
    }
}

object WidgetStore {
    private const val TAG = "MusicWidget"
    private const val PREFS = "ayra_music_widget"
    private const val KEY_HAS_TRACK = "has_track"
    private const val KEY_TITLE = "title"
    private const val KEY_ARTIST = "artist"
    private const val KEY_PLAYING = "is_playing"
    private const val KEY_MEDIA_ID = "media_id"
    private const val KEY_TRACK_ID = "track_id"
    private const val KEY_FAVORITE = "is_favorite"
    private const val KEY_SHUFFLE = "shuffle"
    private const val KEY_REPEAT = "repeat"
    private const val KEY_BASE_COLOR = "base_color"

    fun artFile(context: Context): File = File(context.filesDir, "widget_art.png")

    fun backdropFile(context: Context): File = File(context.filesDir, "widget_backdrop.png")

    fun read(context: Context): WidgetSnapshot {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return WidgetSnapshot(
            hasTrack = prefs.getBoolean(KEY_HAS_TRACK, false),
            title = prefs.getString(KEY_TITLE, "").orEmpty(),
            artist = prefs.getString(KEY_ARTIST, "").orEmpty(),
            isPlaying = prefs.getBoolean(KEY_PLAYING, false),
            mediaId = prefs.getString(KEY_MEDIA_ID, "").orEmpty(),
            trackId = prefs.getLong(KEY_TRACK_ID, 0L),
            isFavorite = prefs.getBoolean(KEY_FAVORITE, false),
            shuffleEnabled = prefs.getBoolean(KEY_SHUFFLE, false),
            repeatMode = prefs.getInt(KEY_REPEAT, 0),
            baseColor = prefs.getInt(KEY_BASE_COLOR, 0),
        )
    }

    fun write(context: Context, snapshot: WidgetSnapshot) {
        context
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_HAS_TRACK, snapshot.hasTrack)
            .putString(KEY_TITLE, snapshot.title)
            .putString(KEY_ARTIST, snapshot.artist)
            .putBoolean(KEY_PLAYING, snapshot.isPlaying)
            .putString(KEY_MEDIA_ID, snapshot.mediaId)
            .putLong(KEY_TRACK_ID, snapshot.trackId)
            .putBoolean(KEY_FAVORITE, snapshot.isFavorite)
            .putBoolean(KEY_SHUFFLE, snapshot.shuffleEnabled)
            .putInt(KEY_REPEAT, snapshot.repeatMode)
            .putInt(KEY_BASE_COLOR, snapshot.baseColor)
            .apply()
    }

    /** Square, unrounded artwork. Each widget size crops and rounds it to its own box. */
    fun loadArt(context: Context): Bitmap? {
        val file = artFile(context)
        if (!file.exists()) return null
        return runCatching { BitmapFactory.decodeFile(file.absolutePath) }.getOrNull()
    }

    fun loadBackdrop(context: Context): Bitmap? {
        val file = backdropFile(context)
        if (!file.exists()) return null
        return runCatching { BitmapFactory.decodeFile(file.absolutePath) }.getOrNull()
    }

    fun saveBackdrop(context: Context, bitmap: Bitmap?) {
        val file = backdropFile(context)
        if (bitmap == null) {
            runCatching { file.delete() }
            return
        }
        runCatching {
            file.outputStream().use { stream -> bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream) }
        }.onFailure { error -> Log.w(TAG, "Unable to store widget backdrop", error) }
    }

    fun saveArt(context: Context, bitmap: Bitmap?) {
        val file = artFile(context)
        if (bitmap == null) {
            runCatching { file.delete() }
            return
        }
        runCatching {
            file.outputStream().use { stream -> bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream) }
        }.onFailure { error -> Log.w(TAG, "Unable to store widget artwork", error) }
    }
}
AYRA_UHCZRGRDKY

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetArt.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetArt.kt <<'AYRA_XJOZWSKHXZ'
package me.ayra.music.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.util.Log
import androidx.palette.graphics.Palette

/** Bitmap helpers for the widgets: artwork decoding, cropping, rounding and card backgrounds. */
object WidgetArt {
    private const val TAG = "MusicWidget"
    private const val STORE_PX = 360
    private const val MAX_RENDER_PX = 340

    fun loadSquare(context: Context, artworkUri: Uri?, artworkData: ByteArray?): Bitmap? {
        val raw = decode(context, artworkUri, artworkData) ?: return null
        return runCatching { square(raw) }
            .onFailure { error -> Log.w(TAG, "Unable to build widget artwork", error) }
            .getOrNull()
    }

    fun dominantColor(bitmap: Bitmap): Int {
        val palette = runCatching { Palette.from(bitmap).generate() }.getOrNull() ?: return 0
        val swatch =
            palette.vibrantSwatch
                ?: palette.darkVibrantSwatch
                ?: palette.mutedSwatch
                ?: palette.dominantSwatch
        return swatch?.rgb ?: 0
    }

    private fun decode(context: Context, artworkUri: Uri?, artworkData: ByteArray?): Bitmap? {
        if (artworkData != null && artworkData.isNotEmpty()) {
            return runCatching {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(artworkData, 0, artworkData.size, bounds)
                val options = BitmapFactory.Options().apply {
                    inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight)
                }
                BitmapFactory.decodeByteArray(artworkData, 0, artworkData.size, options)
            }.getOrNull()
        }
        if (artworkUri == null) return null
        return runCatching {
            val resolver = context.contentResolver
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(artworkUri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, bounds)
            }
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight)
            }
            resolver.openInputStream(artworkUri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, options)
            }
        }.getOrNull()
    }

    private fun sampleSize(width: Int, height: Int): Int {
        if (width <= 0 || height <= 0) return 1
        var sample = 1
        var shortest = minOf(width, height)
        while (shortest / 2 >= STORE_PX) {
            shortest /= 2
            sample *= 2
        }
        return sample
    }

    private fun square(source: Bitmap): Bitmap {
        val side = minOf(source.width, source.height)
        if (side <= 0) return source
        val left = (source.width - side) / 2
        val top = (source.height - side) / 2
        val cropped = Bitmap.createBitmap(source, left, top, side, side)
        if (cropped.width <= STORE_PX) return cropped
        val scaled = Bitmap.createScaledBitmap(cropped, STORE_PX, STORE_PX, true)
        if (scaled !== cropped) cropped.recycle()
        return scaled
    }

    /** Centre-crops [source] to the requested box and rounds its corners. */
    fun cropRounded(
        source: Bitmap,
        widthPx: Int,
        heightPx: Int,
        radiusPx: Float,
        scrim: Boolean = false,
        scrimColor: Int = 0x000000,
    ): Bitmap {
        val width = widthPx.coerceIn(24, MAX_RENDER_PX)
        val height = heightPx.coerceIn(24, MAX_RENDER_PX)
        val scaleFactor = width.toFloat() / widthPx.coerceAtLeast(1)
        val radius = (radiusPx * scaleFactor).coerceAtMost(minOf(width, height) / 2f)

        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val bounds = RectF(0f, 0f, width.toFloat(), height.toFloat())
        val path = Path().apply { addRoundRect(bounds, radius, radius, Path.Direction.CW) }

        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val scale = maxOf(width.toFloat() / source.width, height.toFloat() / source.height)
        val matrix = Matrix().apply {
            postScale(scale, scale)
            postTranslate((width - source.width * scale) / 2f, (height - source.height * scale) / 2f)
        }
        paint.shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(matrix)
        }
        canvas.drawPath(path, paint)

        if (scrim) {
            canvas.save()
            canvas.clipPath(path)
            val scrimPaint = Paint(Paint.ANTI_ALIAS_FLAG)
            // Bottom-anchored only: the cover keeps its real colours above this line. The tint is
            // pulled from the artwork palette so both widgets read as the same family.
            val start = height * 0.45f
            val mid = Color.argb(0x55, Color.red(scrimColor), Color.green(scrimColor), Color.blue(scrimColor))
            val end = Color.argb(0xD9, Color.red(scrimColor), Color.green(scrimColor), Color.blue(scrimColor))
            scrimPaint.shader =
                LinearGradient(
                    0f,
                    start,
                    0f,
                    height.toFloat(),
                    intArrayOf(Color.TRANSPARENT, mid, end),
                    floatArrayOf(0f, 0.5f, 1f),
                    Shader.TileMode.CLAMP,
                )
            canvas.drawRect(0f, start, width.toFloat(), height.toFloat(), scrimPaint)
            canvas.restore()
        }
        return output
    }

    /**
     * Square crop with only the two left corners rounded, for a cover that runs the full height of
     * the card against its left edge.
     */
    fun cropRoundedLeft(source: Bitmap, sizePx: Int, radiusPx: Float): Bitmap {
        val size = sizePx.coerceIn(24, MAX_RENDER_PX)
        val scaleFactor = size.toFloat() / sizePx.coerceAtLeast(1)
        val radius = (radiusPx * scaleFactor).coerceAtMost(size / 2f)
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val bounds = RectF(0f, 0f, size.toFloat(), size.toFloat())
        val radii = floatArrayOf(radius, radius, 0f, 0f, 0f, 0f, radius, radius)
        val path = Path().apply { addRoundRect(bounds, radii, Path.Direction.CW) }
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val scale = maxOf(size.toFloat() / source.width, size.toFloat() / source.height)
        val matrix = Matrix().apply {
            postScale(scale, scale)
            postTranslate((size - source.width * scale) / 2f, (size - source.height * scale) / 2f)
        }
        paint.shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(matrix)
        }
        canvas.drawPath(path, paint)
        return output
    }

    /** Rounded card background with a soft vertical gradient, drawn from the artwork palette. */
    fun cardBackground(
        widthPx: Int,
        heightPx: Int,
        radiusPx: Float,
        topColor: Int,
        bottomColor: Int,
    ): Bitmap {
        val width = widthPx.coerceIn(80, MAX_RENDER_PX)
        val scale = width.toFloat() / widthPx.coerceAtLeast(1)
        val height = (heightPx * scale).toInt().coerceIn(40, MAX_RENDER_PX)
        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader =
            LinearGradient(
                0f,
                0f,
                0f,
                height.toFloat(),
                topColor,
                bottomColor,
                Shader.TileMode.CLAMP,
            )
        val radius = (radiusPx * scale).coerceAtMost(minOf(width, height) / 2f)
        canvas.drawRoundRect(RectF(0f, 0f, width.toFloat(), height.toFloat()), radius, radius, paint)
        return output
    }

    /** Cheap, one-off blurred backdrop: downscale hard, scale back up, then darken. */
    fun blurredBackdrop(source: Bitmap, size: Int): Bitmap {
        val side = size.coerceIn(64, 240)
        val tiny = Bitmap.createScaledBitmap(source, 28, 28, true)
        val blurred = Bitmap.createScaledBitmap(tiny, side, side, true)
        if (tiny !== source && tiny !== blurred) tiny.recycle()
        val output = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        canvas.drawBitmap(blurred, 0f, 0f, null)
        if (blurred !== output) blurred.recycle()
        canvas.drawRect(
            0f,
            0f,
            side.toFloat(),
            side.toFloat(),
            Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x99000000.toInt() },
        )
        return output
    }

    fun roundedFill(widthPx: Int, heightPx: Int, radiusPx: Float, color: Int): Bitmap {
        val width = widthPx.coerceIn(24, MAX_RENDER_PX)
        val height = heightPx.coerceIn(24, MAX_RENDER_PX)
        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
        val radius = (radiusPx * (width.toFloat() / widthPx.coerceAtLeast(1)))
            .coerceAtMost(minOf(width, height) / 2f)
        canvas.drawRoundRect(RectF(0f, 0f, width.toFloat(), height.toFloat()), radius, radius, paint)
        return output
    }
}
AYRA_XJOZWSKHXZ

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetSync.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetSync.kt <<'AYRA_IOQXJUAIOI'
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
AYRA_IOQXJUAIOI

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetActions.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetActions.kt <<'AYRA_LRVVRSRVON'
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
AYRA_LRVVRSRVON

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetActionReceiver.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetActionReceiver.kt <<'AYRA_ARWANDJMYU'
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
AYRA_ARWANDJMYU

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetRenderer.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetRenderer.kt <<'AYRA_JYKQSHUKXZ'
package me.ayra.music.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.media3.common.Player
import me.ayra.music.EXTRA_OPEN_FULLSCREEN_PLAYER
import me.ayra.music.MainActivity
import me.ayra.music.R

/** Draws both widget sizes from the stored playback snapshot. */
object WidgetRenderer {
    private const val REQUEST_OPEN = 300

    private data class CardColors(
        val top: Int,
        val bottom: Int,
        val content: Int,
        val secondary: Int,
    )

    fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        refresh(context, manager, MusicWidgetProvider::class.java, wide = false)
        refresh(context, manager, MusicWidgetWideProvider::class.java, wide = true)
    }

    private fun refresh(
        context: Context,
        manager: AppWidgetManager,
        provider: Class<*>,
        wide: Boolean,
    ) {
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        ids.forEach { appWidgetId ->
            manager.updateAppWidget(appWidgetId, build(context, appWidgetId, manager, wide))
        }
    }

    fun build(
        context: Context,
        appWidgetId: Int,
        manager: AppWidgetManager,
        wide: Boolean,
    ): RemoteViews {
        val snapshot = WidgetStore.read(context)
        val density = context.resources.displayMetrics.density
        val night = isNight(context)
        val colors = cardColors(snapshot.baseColor, night)

        val options = runCatching { manager.getAppWidgetOptions(appWidgetId) }.getOrNull()
        val widthDp =
            options
                ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                ?.takeIf { it > 0 }
                ?: if (wide) 300 else 150
        val heightDp =
            options
                ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
                ?.takeIf { it > 0 }
                ?: 150
        val widthPx = (widthDp * density).toInt().coerceAtLeast(200)
        val heightPx = (heightDp * density).toInt().coerceAtLeast(120)
        val radiusPx = 24f * density

        val layout = if (wide) R.layout.widget_music_wide else R.layout.widget_music
        val views = RemoteViews(context.packageName, layout)
        val art = if (snapshot.hasTrack) WidgetStore.loadArt(context) else null

        val backdrop = if (wide && snapshot.hasTrack) WidgetStore.loadBackdrop(context) else null
        if (wide) {
            if (backdrop != null) {
                views.setImageViewBitmap(
                    R.id.widget_bg,
                    WidgetArt.cropRounded(backdrop, widthPx, heightPx, radiusPx),
                )
            } else {
                views.setImageViewBitmap(
                    R.id.widget_bg,
                    WidgetArt.cardBackground(widthPx, heightPx, radiusPx, colors.top, colors.bottom),
                )
            }
            // Near-full-height square cover, inset 8dp from the card edges, rounded on all corners.
            // Perfectly square: the smaller of the space the card can give it, applied to both sides.
            val artDp = minOf(heightDp - 16, widthDp / 2 - 8).coerceIn(80, 200)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setViewLayoutWidth(R.id.widget_art, artDp.toFloat(), false)
                views.setViewLayoutHeight(R.id.widget_art, artDp.toFloat(), false)
            }
            val artPx = (artDp * density).toInt()
            if (art != null) {
                views.setImageViewBitmap(
                    R.id.widget_art,
                    WidgetArt.cropRounded(art, artPx, artPx, 16f * density),
                )
            } else {
                views.setImageViewBitmap(
                    R.id.widget_art,
                    WidgetArt.roundedFill(artPx, artPx, 16f * density, placeholderColor(night)),
                )
            }

            views.setImageViewResource(
                R.id.widget_heart,
                if (snapshot.isFavorite) {
                    R.drawable.ic_widget_heart_filled
                } else {
                    R.drawable.ic_widget_heart
                },
            )
            tint(views, R.id.widget_heart, colors.content, if (snapshot.isFavorite) 255 else 160)
            tint(views, R.id.widget_shuffle, colors.content, if (snapshot.shuffleEnabled) 255 else 160)
            tint(
                views,
                R.id.widget_repeat,
                colors.content,
                if (snapshot.repeatMode != Player.REPEAT_MODE_OFF) 255 else 160,
            )
            tint(views, R.id.widget_queue, colors.content, 200)

            // A filled circle behind play/pause makes it the strongest element of the cluster.
            val playCircle = (46f * density).toInt()
            views.setImageViewBitmap(
                R.id.widget_play_bg,
                WidgetArt.roundedFill(playCircle, playCircle, playCircle / 2f, colors.content),
            )

            val secondary = if (snapshot.hasTrack) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.widget_heart, secondary)
            views.setViewVisibility(R.id.widget_shuffle, secondary)
            views.setViewVisibility(R.id.widget_repeat, secondary)
            views.setViewVisibility(R.id.widget_queue, secondary)

            views.setOnClickPendingIntent(
                R.id.widget_heart,
                actionIntent(context, WidgetActionReceiver.ACTION_FAVORITE, 201),
            )
            views.setOnClickPendingIntent(
                R.id.widget_shuffle,
                actionIntent(context, WidgetActionReceiver.ACTION_SHUFFLE, 202),
            )
            views.setOnClickPendingIntent(
                R.id.widget_repeat,
                actionIntent(context, WidgetActionReceiver.ACTION_REPEAT, 203),
            )
            views.setOnClickPendingIntent(
                R.id.widget_queue,
                actionIntent(context, WidgetActionReceiver.ACTION_OPEN, 204),
            )
        } else {
            // A true square: the shorter side of the cell, centred, with the rest of the cell left
            // transparent so the launcher's wallpaper shows through.
            val sideDp = minOf(widthDp, heightDp)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setViewLayoutWidth(R.id.widget_card, sideDp.toFloat(), false)
                views.setViewLayoutHeight(R.id.widget_card, sideDp.toFloat(), false)
            }
            val sidePx = (sideDp * density).toInt().coerceAtLeast(160)
            if (art != null) {
                views.setImageViewBitmap(
                    R.id.widget_bg,
                    WidgetArt.cropRounded(
                        art,
                        sidePx,
                        sidePx,
                        radiusPx,
                        scrim = true,
                        scrimColor = scrimTint(snapshot.baseColor),
                    ),
                )
            } else {
                views.setImageViewBitmap(
                    R.id.widget_bg,
                    WidgetArt.cardBackground(sidePx, sidePx, radiusPx, colors.top, colors.bottom),
                )
            }
        }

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
        val onPaletteCard = wide && backdrop == null
        val contentColor = if (onPaletteCard) colors.content else Color.WHITE
        val secondaryColor = if (onPaletteCard) colors.secondary else 0xCCFFFFFF.toInt()

        views.setTextViewText(R.id.widget_title, title)
        views.setTextViewText(R.id.widget_subtitle, subtitle)
        views.setTextColor(R.id.widget_title, contentColor)
        views.setTextColor(R.id.widget_subtitle, secondaryColor)

        views.setImageViewResource(
            R.id.widget_play_pause,
            if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
        )
        val playGlyph =
            if (wide) {
                if (colors.content == Color.WHITE) colors.top else Color.WHITE
            } else {
                contentColor
            }
        tint(views, R.id.widget_play_pause, playGlyph, 255)
        tint(views, R.id.widget_previous, contentColor, 220)
        tint(views, R.id.widget_next, contentColor, 220)

        val transport = if (snapshot.hasTrack) View.VISIBLE else View.GONE
        views.setViewVisibility(R.id.widget_previous, transport)
        views.setViewVisibility(R.id.widget_next, transport)

        views.setOnClickPendingIntent(
            R.id.widget_previous,
            actionIntent(context, WidgetActionReceiver.ACTION_PREVIOUS, 101),
        )
        views.setOnClickPendingIntent(
            R.id.widget_next,
            actionIntent(context, WidgetActionReceiver.ACTION_NEXT, 102),
        )
        views.setOnClickPendingIntent(
            R.id.widget_play_pause,
            actionIntent(context, WidgetActionReceiver.ACTION_TOGGLE, 103),
        )

        val openIntent = openAppIntent(context, snapshot.hasTrack)
        if (wide) {
            views.setOnClickPendingIntent(R.id.widget_root, openIntent)
            views.setOnClickPendingIntent(R.id.widget_art, openIntent)
        } else {
            views.setOnClickPendingIntent(R.id.widget_card, openIntent)
        }
        return views
    }

    private fun tint(views: RemoteViews, viewId: Int, color: Int, alpha: Int) {
        views.setInt(
            viewId,
            "setColorFilter",
            Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color)),
        )
    }

    private fun actionIntent(context: Context, action: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, WidgetActionReceiver::class.java).setAction(action)
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun openAppIntent(context: Context, hasTrack: Boolean): PendingIntent {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_OPEN_FULLSCREEN_PLAYER, hasTrack)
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

    private fun scrimTint(baseColor: Int): Int {
        if (baseColor == 0) return 0x000000
        val hsv = FloatArray(3)
        Color.colorToHSV(baseColor, hsv)
        return Color.HSVToColor(
            floatArrayOf(hsv[0], (hsv[1] * 0.7f).coerceIn(0.1f, 0.6f), 0.10f),
        )
    }

    private fun isNight(context: Context): Boolean {
        val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return mode == Configuration.UI_MODE_NIGHT_YES
    }

    private fun placeholderColor(night: Boolean): Int =
        if (night) 0x33FFFFFF else 0x1F000000

    private fun cardColors(baseColor: Int, night: Boolean): CardColors {
        if (baseColor == 0) {
            return if (night) {
                CardColors(0xFF232326.toInt(), 0xFF141416.toInt(), Color.WHITE, 0xB3FFFFFF.toInt())
            } else {
                CardColors(
                    0xFFF7F7FA.toInt(),
                    0xFFE7E7ED.toInt(),
                    0xFF17171B.toInt(),
                    0xFF5A5A63.toInt(),
                )
            }
        }
        val hsv = FloatArray(3)
        Color.colorToHSV(baseColor, hsv)
        return if (night) {
            val saturation = (hsv[1] * 0.55f).coerceIn(0.08f, 0.45f)
            CardColors(
                top = Color.HSVToColor(floatArrayOf(hsv[0], saturation, 0.24f)),
                bottom =
                    Color.HSVToColor(
                        floatArrayOf(hsv[0], (saturation * 1.15f).coerceAtMost(0.6f), 0.13f),
                    ),
                content = Color.WHITE,
                secondary = 0xB3FFFFFF.toInt(),
            )
        } else {
            val saturation = (hsv[1] * 0.4f).coerceIn(0.04f, 0.3f)
            CardColors(
                top = Color.HSVToColor(floatArrayOf(hsv[0], saturation, 0.99f)),
                bottom =
                    Color.HSVToColor(
                        floatArrayOf(hsv[0], (saturation * 1.25f).coerceAtMost(0.4f), 0.9f),
                    ),
                content = 0xFF17171B.toInt(),
                secondary = 0xFF5A5A63.toInt(),
            )
        }
    }
}
AYRA_JYKQSHUKXZ

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt)"
cat > app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt <<'AYRA_XDVEOZMEQB'
package me.ayra.music.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** 2x2 widget: full-bleed artwork with the track text and transport row over it. */
class MusicWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(
                appWidgetId,
                WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = false),
            )
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(
            appWidgetId,
            WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = false),
        )
    }

    companion object {
        fun refreshAll(context: Context) {
            WidgetRenderer.refreshAll(context)
        }
    }
}
AYRA_XDVEOZMEQB

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/MusicWidgetWideProvider.kt)"
cat > app/src/main/java/me/ayra/music/widget/MusicWidgetWideProvider.kt <<'AYRA_ZZEMRLDYZQ'
package me.ayra.music.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** 2x4 widget: wide card with the artwork on the left and the full button row underneath. */
class MusicWidgetWideProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(
                appWidgetId,
                WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = true),
            )
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(
            appWidgetId,
            WidgetRenderer.build(context, appWidgetId, appWidgetManager, wide = true),
        )
    }

    companion object {
        fun refreshAll(context: Context) {
            WidgetRenderer.refreshAll(context)
        }
    }
}
AYRA_ZZEMRLDYZQ

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/FavoriteSync.kt)"
cat > app/src/main/java/me/ayra/music/widget/FavoriteSync.kt <<'AYRA_CCSOHEATQV'
package me.ayra.music.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat

/**
 * Keeps the running app in step when the widget toggles a favourite. The widget writes the same
 * database rows the app writes; this broadcast tells a live app to reload them.
 */
object FavoriteSync {
    const val ACTION_FAVORITE_CHANGED = "me.ayra.music.widget.action.FAVORITE_CHANGED"

    fun broadcast(context: Context) {
        runCatching {
            context.applicationContext.sendBroadcast(
                Intent(ACTION_FAVORITE_CHANGED).setPackage(context.packageName),
            )
        }
    }

    fun register(context: Context, onChanged: () -> Unit) {
        val receiver =
            object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    onChanged()
                }
            }
        ContextCompat.registerReceiver(
            context.applicationContext,
            receiver,
            IntentFilter(ACTION_FAVORITE_CHANGED),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }
}
AYRA_CCSOHEATQV

mkdir -p "$(dirname app/src/main/res/layout/widget_music.xml)"
cat > app/src/main/res/layout/widget_music.xml <<'AYRA_TYYSJKGJHU'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent">

    <FrameLayout
        android:id="@+id/widget_card"
        android:layout_width="150dp"
        android:layout_height="150dp"
        android:layout_gravity="center"
        android:background="@drawable/widget_card_background">

        <ImageView
            android:id="@+id/widget_bg"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:contentDescription="@string/widget_album_art"
            android:scaleType="centerCrop" />

        <LinearLayout
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:gravity="bottom"
            android:orientation="vertical"
            android:padding="12dp">

            <TextView
                android:id="@+id/widget_title"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:maxLines="1"
                android:shadowColor="#99000000"
                android:shadowDx="0"
                android:shadowDy="1"
                android:shadowRadius="4"
                android:textColor="#FFFFFFFF"
                android:textSize="15sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/widget_subtitle"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="1dp"
                android:ellipsize="end"
                android:maxLines="1"
                android:shadowColor="#99000000"
                android:shadowDx="0"
                android:shadowDy="1"
                android:shadowRadius="4"
                android:textColor="#D9FFFFFF"
                android:textSize="12sp" />

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="38dp"
                android:layout_marginTop="4dp"
                android:orientation="horizontal">

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_previous"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_previous"
                        android:padding="8dp"
                        android:src="@drawable/ic_widget_previous" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_play_pause"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_play_pause"
                        android:padding="6dp"
                        android:src="@drawable/ic_widget_play" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_next"
                        android:layout_width="38dp"
                        android:layout_height="38dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_next"
                        android:padding="8dp"
                        android:src="@drawable/ic_widget_next" />
                </FrameLayout>
            </LinearLayout>
        </LinearLayout>
    </FrameLayout>
</FrameLayout>
AYRA_TYYSJKGJHU

mkdir -p "$(dirname app/src/main/res/layout/widget_music_wide.xml)"
cat > app/src/main/res/layout/widget_music_wide.xml <<'AYRA_EEBAELXLVS'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_card_background">

    <ImageView
        android:id="@+id/widget_bg"
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:contentDescription="@string/widget_album_art"
        android:scaleType="fitXY" />

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="match_parent"
        android:orientation="horizontal"
        android:padding="8dp">

        <ImageView
            android:id="@+id/widget_art"
            android:layout_width="135dp"
            android:layout_height="match_parent"
            android:contentDescription="@string/widget_album_art"
            android:scaleType="centerCrop"
            android:src="@drawable/widget_art_placeholder" />

        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="match_parent"
            android:layout_weight="1"
            android:gravity="center_vertical"
            android:orientation="vertical"
            android:paddingStart="12dp"
            android:paddingTop="10dp"
            android:paddingEnd="12dp"
            android:paddingBottom="10dp">

            <TextView
                android:id="@+id/widget_title"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:maxLines="1"
                android:textColor="#FFFFFFFF"
                android:textSize="16sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/widget_subtitle"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:ellipsize="end"
                android:maxLines="1"
                android:textColor="#B3FFFFFF"
                android:textSize="12sp" />

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="52dp"
                android:layout_marginTop="6dp"
                android:gravity="center_vertical"
                android:orientation="horizontal">

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_previous"
                        android:layout_width="36dp"
                        android:layout_height="36dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_previous"
                        android:padding="5dp"
                        android:src="@drawable/ic_widget_previous" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1.4">

                    <ImageView
                        android:id="@+id/widget_play_bg"
                        android:layout_width="46dp"
                        android:layout_height="46dp"
                        android:layout_gravity="center"
                        android:contentDescription="@null" />

                    <ImageView
                        android:id="@+id/widget_play_pause"
                        android:layout_width="46dp"
                        android:layout_height="46dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_play_pause"
                        android:padding="11dp"
                        android:src="@drawable/ic_widget_play" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_next"
                        android:layout_width="36dp"
                        android:layout_height="36dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_next"
                        android:padding="5dp"
                        android:src="@drawable/ic_widget_next" />
                </FrameLayout>
            </LinearLayout>

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="34dp"
                android:layout_marginTop="4dp"
                android:gravity="center_vertical"
                android:orientation="horizontal">

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1.3">

                    <ImageView
                        android:id="@+id/widget_heart"
                        android:layout_width="34dp"
                        android:layout_height="34dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_favorite"
                        android:padding="5dp"
                        android:src="@drawable/ic_widget_heart" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_shuffle"
                        android:layout_width="30dp"
                        android:layout_height="30dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_shuffle"
                        android:padding="7dp"
                        android:src="@drawable/ic_widget_shuffle" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_repeat"
                        android:layout_width="30dp"
                        android:layout_height="30dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_repeat"
                        android:padding="7dp"
                        android:src="@drawable/ic_widget_repeat" />
                </FrameLayout>

                <FrameLayout
                    android:layout_width="0dp"
                    android:layout_height="match_parent"
                    android:layout_weight="1">

                    <ImageView
                        android:id="@+id/widget_queue"
                        android:layout_width="30dp"
                        android:layout_height="30dp"
                        android:layout_gravity="center"
                        android:contentDescription="@string/widget_queue"
                        android:padding="7dp"
                        android:src="@drawable/ic_widget_queue" />
                </FrameLayout>
            </LinearLayout>
        </LinearLayout>
    </LinearLayout>
</FrameLayout>
AYRA_EEBAELXLVS

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_play.xml)"
cat > app/src/main/res/drawable/ic_widget_play.xml <<'AYRA_SIBSFKCYKQ'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M8,5v14l11,-7z" />
</vector>
AYRA_SIBSFKCYKQ

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_pause.xml)"
cat > app/src/main/res/drawable/ic_widget_pause.xml <<'AYRA_QWANWLJKXS'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,19h4V5H6v14zM14,5v14h4V5h-4z" />
</vector>
AYRA_QWANWLJKXS

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_next.xml)"
cat > app/src/main/res/drawable/ic_widget_next.xml <<'AYRA_WOLPSLYIET'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,18l8.5,-6L6,6v12zM16,6v12h2V6h-2z" />
</vector>
AYRA_WOLPSLYIET

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_previous.xml)"
cat > app/src/main/res/drawable/ic_widget_previous.xml <<'AYRA_RKHAAEKKFT'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,6h2v12H6zM9.5,12l8.5,6V6z" />
</vector>
AYRA_RKHAAEKKFT

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_heart.xml)"
cat > app/src/main/res/drawable/ic_widget_heart.xml <<'AYRA_TEWIDIUPJH'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M16.5,3c-1.74,0 -3.41,0.81 -4.5,2.09C10.91,3.81 9.24,3 7.5,3 4.42,3 2,5.42 2,8.5c0,3.78 3.4,6.86 8.55,11.54L12,21.35l1.45,-1.32C18.6,15.36 22,12.28 22,8.5 22,5.42 19.58,3 16.5,3zM12.1,18.55l-0.1,0.1 -0.1,-0.1C7.14,14.24 4,11.39 4,8.5 4,6.5 5.5,5 7.5,5c1.54,0 3.04,0.99 3.57,2.36h1.87C13.46,5.99 14.96,5 16.5,5c2,0 3.5,1.5 3.5,3.5 0,2.89 -3.14,5.74 -7.9,10.05z" />
</vector>
AYRA_TEWIDIUPJH

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_heart_filled.xml)"
cat > app/src/main/res/drawable/ic_widget_heart_filled.xml <<'AYRA_EGARJPXUMC'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M12,21.35l-1.45,-1.32C5.4,15.36 2,12.28 2,8.5 2,5.42 4.42,3 7.5,3c1.74,0 3.41,0.81 4.5,2.09C13.09,3.81 14.76,3 16.5,3 19.58,3 22,5.42 22,8.5c0,3.78 -3.4,6.86 -8.55,11.54L12,21.35z" />
</vector>
AYRA_EGARJPXUMC

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_shuffle.xml)"
cat > app/src/main/res/drawable/ic_widget_shuffle.xml <<'AYRA_QJSKHZDEAJ'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M10.59,9.17L5.41,4 4,5.41l5.17,5.17 1.42,-1.41zM14.5,4l2.04,2.04L4,18.59 5.41,20 17.96,7.46 20,9.5V4h-5.5zM14.83,13.41l-1.41,1.41 3.13,3.13L14.5,20H20v-5.5l-2.04,2.04 -3.13,-3.13z" />
</vector>
AYRA_QJSKHZDEAJ

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_repeat.xml)"
cat > app/src/main/res/drawable/ic_widget_repeat.xml <<'AYRA_UNNEKPCRWS'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M7,7h10v3l4,-4 -4,-4v3H5v6h2V7zM17,17H7v-3l-4,4 4,4v-3h12v-6h-2v4z" />
</vector>
AYRA_UNNEKPCRWS

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_queue.xml)"
cat > app/src/main/res/drawable/ic_widget_queue.xml <<'AYRA_JPFVGRSGSZ'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M15,6H3v2h12V6zM15,10H3v2h12v-2zM3,16h8v-2H3v2zM17,6v8.18C16.69,14.07 16.35,14 16,14c-1.66,0 -3,1.34 -3,3s1.34,3 3,3 3,-1.34 3,-3V8h3V6h-5z" />
</vector>
AYRA_JPFVGRSGSZ

mkdir -p "$(dirname app/src/main/res/drawable/widget_card_background.xml)"
cat > app/src/main/res/drawable/widget_card_background.xml <<'AYRA_ZTBJAHEKNT'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/widget_card" />
    <corners android:radius="24dp" />
</shape>
AYRA_ZTBJAHEKNT

mkdir -p "$(dirname app/src/main/res/drawable/widget_art_placeholder.xml)"
cat > app/src/main/res/drawable/widget_art_placeholder.xml <<'AYRA_OKMPGMTRTS'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item>
        <shape android:shape="rectangle">
            <solid android:color="@color/widget_art_placeholder" />
            <corners android:radius="11dp" />
        </shape>
    </item>
    <item
        android:width="30dp"
        android:height="30dp"
        android:drawable="@drawable/ic_music_note"
        android:gravity="center" />
</layer-list>
AYRA_OKMPGMTRTS

mkdir -p "$(dirname app/src/main/res/values/widget_colors.xml)"
cat > app/src/main/res/values/widget_colors.xml <<'AYRA_AATNSDSHEZ'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F7FFFFFF</color>
    <color name="widget_text_primary">#FF17171B</color>
    <color name="widget_text_secondary">#FF63636B</color>
    <color name="widget_icon">#FF17171B</color>
    <color name="widget_ripple">#2417171B</color>
    <color name="widget_art_placeholder">#1F17171B</color>
</resources>
AYRA_AATNSDSHEZ

mkdir -p "$(dirname app/src/main/res/values-night/widget_colors.xml)"
cat > app/src/main/res/values-night/widget_colors.xml <<'AYRA_ZKFDAYETZW'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F21C1C1E</color>
    <color name="widget_text_primary">#FFFFFFFF</color>
    <color name="widget_text_secondary">#FFB0B0B8</color>
    <color name="widget_icon">#FFFFFFFF</color>
    <color name="widget_ripple">#33FFFFFF</color>
    <color name="widget_art_placeholder">#33FFFFFF</color>
</resources>
AYRA_ZKFDAYETZW

mkdir -p "$(dirname app/src/main/res/values/widget_strings.xml)"
cat > app/src/main/res/values/widget_strings.xml <<'AYRA_QJLHZHDZPF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="widget_label">Ayra Music</string>
    <string name="widget_wide_label">Ayra Music wide</string>
    <string name="widget_description">Album art with track info and playback controls for Ayra Music.</string>
    <string name="widget_wide_description">Wide Ayra Music card with artwork, track info, transport, shuffle, repeat and favourite.</string>
    <string name="widget_idle_title">Nothing playing</string>
    <string name="widget_idle_subtitle">Tap to open Ayra Music</string>
    <string name="widget_unknown_artist">Unknown artist</string>
    <string name="widget_album_art">Album art</string>
    <string name="widget_previous">Previous track</string>
    <string name="widget_next">Next track</string>
    <string name="widget_play_pause">Play or pause</string>
    <string name="widget_favorite">Favourite</string>
    <string name="widget_shuffle">Shuffle</string>
    <string name="widget_repeat">Repeat</string>
    <string name="widget_queue">Open player</string>
</resources>
AYRA_QJLHZHDZPF

mkdir -p "$(dirname app/src/main/res/xml/music_widget_info.xml)"
cat > app/src/main/res/xml/music_widget_info.xml <<'AYRA_SBDCEIPWSO'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/widget_description"
    android:initialLayout="@layout/widget_music"
    android:minHeight="110dp"
    android:minResizeHeight="110dp"
    android:minResizeWidth="110dp"
    android:minWidth="110dp"
    android:previewLayout="@layout/widget_music"
    android:resizeMode="none"
    android:targetCellHeight="2"
    android:targetCellWidth="2"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen" />
AYRA_SBDCEIPWSO

mkdir -p "$(dirname app/src/main/res/xml/music_widget_wide_info.xml)"
cat > app/src/main/res/xml/music_widget_wide_info.xml <<'AYRA_PDXLLZWPQY'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/widget_wide_description"
    android:initialLayout="@layout/widget_music_wide"
    android:minHeight="110dp"
    android:minResizeHeight="110dp"
    android:minResizeWidth="250dp"
    android:minWidth="250dp"
    android:previewLayout="@layout/widget_music_wide"
    android:resizeMode="none"
    android:targetCellHeight="2"
    android:targetCellWidth="4"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen" />
AYRA_PDXLLZWPQY

mkdir -p "$(dirname patch_widget.py)"
cat > patch_widget.py <<'AYRA_NTITATMCBC'
#!/usr/bin/env python3
"""Wires the AyraMusic home screen widgets into the fork. Safe to run more than once."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
changed = []

RECEIVERS = """
        <receiver
            android:name=".widget.MusicWidgetProvider"
            android:exported="true"
            android:label="@string/widget_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/music_widget_info" />
        </receiver>

        <receiver
            android:name=".widget.MusicWidgetWideProvider"
            android:exported="true"
            android:label="@string/widget_wide_label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/music_widget_wide_info" />
        </receiver>

        <receiver
            android:name=".widget.WidgetActionReceiver"
            android:exported="false" />
    </application>"""

FAVORITE_SYNC = """        me.ayra.music.widget.FavoriteSync.register(application) {
            viewModelScope.launch(Dispatchers.IO) {
                val widgetFavoriteItems =
                    LibraryDatabase.get(getApplication<Application>()).libraryDao().loadLibraryFavorites()
                _library.update { state ->
                    state.copy(
                        favorites = widgetFavoriteItems.trackIds(),
                        favoriteItems = widgetFavoriteItems,
                    )
                }
            }
        }
"""


def read(relative):
    return (ROOT / relative).read_text(encoding="utf-8")


def write(relative, text):
    (ROOT / relative).write_text(text, encoding="utf-8")
    changed.append(relative)


def require(text, needle, relative):
    if needle not in text:
        sys.exit(f"patch anchor missing in {relative}: {needle!r}")


manifest_path = "app/src/main/AndroidManifest.xml"
manifest = read(manifest_path)
if "MusicWidgetWideProvider" not in manifest:
    require(manifest, "\n    </application>", manifest_path)
    manifest = re.sub(
        r'\n\s*<receiver\s+android:name="\.widget\.MusicWidgetProvider".*?</receiver>',
        "",
        manifest,
        flags=re.S,
    )
    manifest = manifest.replace("\n    </application>", RECEIVERS, 1)
    write(manifest_path, manifest)

service_path = "app/src/main/java/me/ayra/music/MusicPlaybackService.kt"
service = read(service_path)
if "WidgetSync.attach" not in service:
    anchor = "            .setCallback(playbackSessionCallback())\n            .build()\n"
    require(service, anchor, service_path)
    service = service.replace(
        anchor,
        anchor + "        me.ayra.music.widget.WidgetSync.attach(this, player)\n",
        1,
    )
    write(service_path, service)

main_path = "app/src/main/java/me/ayra/music/MainActivity.kt"
main = read(main_path)

if "FavoriteSync.register" not in main:
    anchor = "        AppEvents.rescanLibrary += rescanLibraryObserver\n"
    require(main, anchor, main_path)
    main = main.replace(anchor, FAVORITE_SYNC + anchor, 1)
    write(main_path, main)

main = read(main_path)
if "MusicWidgetProvider.refreshAll(getApplication())" not in main:
    anchor = "            libraryScanner.setFavoriteItem(type, normalizedKey, favoriteNow)\n"
    require(main, anchor, main_path)
    main = main.replace(
        anchor,
        anchor + "            me.ayra.music.widget.MusicWidgetProvider.refreshAll(getApplication())\n",
        1,
    )
    write(main_path, main)

strings_path = "app/src/main/res/values/strings.xml"
strings = read(strings_path)
if '<string name="app_name">Music</string>' in strings:
    strings = strings.replace(
        '<string name="app_name">Music</string>',
        '<string name="app_name">Ayra Music</string>',
        1,
    )
    write(strings_path, strings)

settings_path = "settings.gradle.kts"
settings = read(settings_path)
if "vgmstream-core" in settings:
    settings = re.sub(
        r'\ninclude\(":vgmstream-core"\)\nproject\(":vgmstream-core"\)\.projectDir = file\("vgmstream-android/vgmstream-core"\)\ninclude\(":vgmstream-media3"\)\nproject\(":vgmstream-media3"\)\.projectDir = file\("vgmstream-android/vgmstream-media3"\)',
        "",
        settings,
        count=1,
    )
    if "vgmstream-core" in settings:
        sys.exit("failed to drop vgmstream modules from settings.gradle.kts")
    write(settings_path, settings)

gradle_path = "app/build.gradle.kts"
gradle = read(gradle_path)

if "if (keystorePropertiesFile.exists()) {" not in gradle:
    gradle = gradle.replace(
        "keystoreProperties.load(FileInputStream(keystorePropertiesFile))",
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
        "}",
        1,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'signingConfig = signingConfigs["release"]' in gradle:
    gradle = gradle.replace(
        'signingConfig = signingConfigs["release"]',
        'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]',
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if re.search(r'\n\s*add\("(?:debug|release)VGM(?:YTM)?Implementation", project\(":vgmstream-', gradle):
    gradle = re.sub(
        r'\n\s*add\("(?:debug|release)VGM(?:YTM)?Implementation", project\(":vgmstream-(?:core|media3)"\)\)',
        "",
        gradle,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'applicationId = "me.ayra.music"' in gradle:
    gradle = gradle.replace(
        'applicationId = "me.ayra.music"',
        'applicationId = "me.ayra.music.widget"',
        1,
    )
    write(gradle_path, gradle)

gradle = read(gradle_path)
if "versionCode = 6" not in gradle:
    gradle = re.sub(r"versionCode = \d+", "versionCode = 6", gradle, count=1)
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'versionName = "1.3.2-widget"' not in gradle:
    gradle = re.sub(r'versionName = "[^"]*"', 'versionName = "1.3.2-widget"', gradle, count=1)
    write(gradle_path, gradle)

gradle = read(gradle_path)
if "isShrinkResources = true" not in gradle:
    gradle = gradle.replace("isShrinkResources = false", "isShrinkResources = true")
    write(gradle_path, gradle)

print("patched:", ", ".join(sorted(set(changed))) if changed else "nothing (already applied)")
AYRA_NTITATMCBC

python3 patch_widget.py
