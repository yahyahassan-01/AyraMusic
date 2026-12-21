#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetStore.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetStore.kt <<'AYRA_YHKZPZBFZE'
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
AYRA_YHKZPZBFZE

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetArt.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetArt.kt <<'AYRA_HLGPLHAHZK'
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
        // A tiny sample is all we keep: the picture is never drawn, only the colour fields that
        // survive a hard blur, so nothing recognisable of the artwork remains on the card.
        val tiny = Bitmap.createScaledBitmap(source, 12, 12, true)
        val dominant = prominentColor(tiny)
        val band2 = averageColor(tiny, fromRow = 3, toRow = 6)
        val band3 = averageColor(tiny, fromRow = 6, toRow = 9)
        val band4 = averageColor(tiny, fromRow = 9, toRow = 12)
        val output = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val colors =
            intArrayOf(
                shade(dominant, 0.80f),
                shade(band2, 0.62f),
                shade(band3, 0.52f),
                shade(band4, 0.44f),
            )
        val positions = floatArrayOf(0f, 0.34f, 0.68f, 1f)
        val gradient =
            LinearGradient(
                0f,
                0f,
                0f,
                side.toFloat(),
                colors,
                positions,
                Shader.TileMode.CLAMP,
            )
        canvas.drawRect(
            0f,
            0f,
            side.toFloat(),
            side.toFloat(),
            Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = gradient },
        )
        if (tiny !== source) tiny.recycle()
        return output
    }

    private fun prominentColor(tiny: Bitmap): Int {
        val counts = HashMap<Int, Int>()
        val sums = HashMap<Int, LongArray>()
        for (y in 0 until tiny.height) {
            for (x in 0 until tiny.width) {
                val color = tiny.getPixel(x, y)
                val key =
                    ((Color.red(color) shr 5) shl 6) or
                        ((Color.green(color) shr 5) shl 3) or
                        (Color.blue(color) shr 5)
                counts[key] = (counts[key] ?: 0) + 1
                val sum = sums.getOrPut(key) { LongArray(3) }
                sum[0] += Color.red(color).toLong()
                sum[1] += Color.green(color).toLong()
                sum[2] += Color.blue(color).toLong()
            }
        }
        // Prefer the prominent colour, not just the biggest area: a bright subject in a dark
        // photo should lead the card, so brighter buckets are weighted up.
        val key =
            counts.maxByOrNull { entry ->
                val sum = sums[entry.key] ?: return@maxByOrNull 0.0
                val n = entry.value.toDouble().coerceAtLeast(1.0)
                val value = ((sum[0] + sum[1] + sum[2]) / (3.0 * n)) / 255.0
                entry.value * (0.35 + 0.65 * value)
            }?.key ?: return Color.DKGRAY
        val count = (counts[key] ?: 1).toLong()
        val sum = sums[key] ?: return Color.DKGRAY
        return Color.rgb(
            (sum[0] / count).toInt().coerceIn(0, 255),
            (sum[1] / count).toInt().coerceIn(0, 255),
            (sum[2] / count).toInt().coerceIn(0, 255),
        )
    }

    private fun averageColor(tiny: Bitmap, fromRow: Int, toRow: Int = tiny.height): Int {
        var r = 0L
        var g = 0L
        var b = 0L
        var n = 0L
        val end = toRow.coerceIn(fromRow + 1, tiny.height)
        for (y in fromRow.coerceIn(0, tiny.height - 1) until end) {
            for (x in 0 until tiny.width) {
                val color = tiny.getPixel(x, y)
                r += Color.red(color)
                g += Color.green(color)
                b += Color.blue(color)
                n++
            }
        }
        if (n == 0L) return Color.DKGRAY
        return Color.rgb((r / n).toInt(), (g / n).toInt(), (b / n).toInt())
    }

    private fun shade(color: Int, factor: Float): Int =
        Color.rgb(
            (Color.red(color) * factor).toInt().coerceIn(0, 255),
            (Color.green(color) * factor).toInt().coerceIn(0, 255),
            (Color.blue(color) * factor).toInt().coerceIn(0, 255),
        )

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
AYRA_HLGPLHAHZK

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetSync.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetSync.kt <<'AYRA_YHSDCIFLCH'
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
AYRA_YHSDCIFLCH

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetActions.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetActions.kt <<'AYRA_SAFGSRKZTK'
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
AYRA_SAFGSRKZTK

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetActionReceiver.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetActionReceiver.kt <<'AYRA_GKAGFNRPHA'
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
AYRA_GKAGFNRPHA

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetRenderer.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetRenderer.kt <<'AYRA_LYPRCLQYKZ'
package me.ayra.music.widget

import android.util.TypedValue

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
            val artDp = minOf(heightDp - 10, (widthDp * 46) / 100).coerceIn(80, 240)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setViewLayoutWidth(R.id.widget_art, artDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
                views.setViewLayoutHeight(R.id.widget_art, artDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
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
                views.setViewLayoutWidth(R.id.widget_card, sideDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
                views.setViewLayoutHeight(R.id.widget_card, sideDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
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
AYRA_LYPRCLQYKZ

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt)"
cat > app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt <<'AYRA_YDBVNOEOPR'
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
AYRA_YDBVNOEOPR

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/MusicWidgetWideProvider.kt)"
cat > app/src/main/java/me/ayra/music/widget/MusicWidgetWideProvider.kt <<'AYRA_ILMRXNIEWT'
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
AYRA_ILMRXNIEWT

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/FavoriteSync.kt)"
cat > app/src/main/java/me/ayra/music/widget/FavoriteSync.kt <<'AYRA_MFZVCVHLNW'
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
AYRA_MFZVCVHLNW

mkdir -p "$(dirname app/src/main/res/layout/widget_music.xml)"
cat > app/src/main/res/layout/widget_music.xml <<'AYRA_FGXBXIYYTW'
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
AYRA_FGXBXIYYTW

mkdir -p "$(dirname app/src/main/res/layout/widget_music_wide.xml)"
cat > app/src/main/res/layout/widget_music_wide.xml <<'AYRA_PZVKCGSPHM'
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
        android:padding="5dp">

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
AYRA_PZVKCGSPHM

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_play.xml)"
cat > app/src/main/res/drawable/ic_widget_play.xml <<'AYRA_PAMOZKOUCD'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M8,5v14l11,-7z" />
</vector>
AYRA_PAMOZKOUCD

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_pause.xml)"
cat > app/src/main/res/drawable/ic_widget_pause.xml <<'AYRA_KBWJVQLPCH'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,19h4V5H6v14zM14,5v14h4V5h-4z" />
</vector>
AYRA_KBWJVQLPCH

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_next.xml)"
cat > app/src/main/res/drawable/ic_widget_next.xml <<'AYRA_TYNSIZCWPV'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,18l8.5,-6L6,6v12zM16,6v12h2V6h-2z" />
</vector>
AYRA_TYNSIZCWPV

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_previous.xml)"
cat > app/src/main/res/drawable/ic_widget_previous.xml <<'AYRA_VBPSCISNUC'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,6h2v12H6zM9.5,12l8.5,6V6z" />
</vector>
AYRA_VBPSCISNUC

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_heart.xml)"
cat > app/src/main/res/drawable/ic_widget_heart.xml <<'AYRA_IMOIBTPXHT'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M16.5,3c-1.74,0 -3.41,0.81 -4.5,2.09C10.91,3.81 9.24,3 7.5,3 4.42,3 2,5.42 2,8.5c0,3.78 3.4,6.86 8.55,11.54L12,21.35l1.45,-1.32C18.6,15.36 22,12.28 22,8.5 22,5.42 19.58,3 16.5,3zM12.1,18.55l-0.1,0.1 -0.1,-0.1C7.14,14.24 4,11.39 4,8.5 4,6.5 5.5,5 7.5,5c1.54,0 3.04,0.99 3.57,2.36h1.87C13.46,5.99 14.96,5 16.5,5c2,0 3.5,1.5 3.5,3.5 0,2.89 -3.14,5.74 -7.9,10.05z" />
</vector>
AYRA_IMOIBTPXHT

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_heart_filled.xml)"
cat > app/src/main/res/drawable/ic_widget_heart_filled.xml <<'AYRA_TAJOUKGSNH'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M12,21.35l-1.45,-1.32C5.4,15.36 2,12.28 2,8.5 2,5.42 4.42,3 7.5,3c1.74,0 3.41,0.81 4.5,2.09C13.09,3.81 14.76,3 16.5,3 19.58,3 22,5.42 22,8.5c0,3.78 -3.4,6.86 -8.55,11.54L12,21.35z" />
</vector>
AYRA_TAJOUKGSNH

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_shuffle.xml)"
cat > app/src/main/res/drawable/ic_widget_shuffle.xml <<'AYRA_BQVLVYPTZN'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M10.59,9.17L5.41,4 4,5.41l5.17,5.17 1.42,-1.41zM14.5,4l2.04,2.04L4,18.59 5.41,20 17.96,7.46 20,9.5V4h-5.5zM14.83,13.41l-1.41,1.41 3.13,3.13L14.5,20H20v-5.5l-2.04,2.04 -3.13,-3.13z" />
</vector>
AYRA_BQVLVYPTZN

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_repeat.xml)"
cat > app/src/main/res/drawable/ic_widget_repeat.xml <<'AYRA_WVPMEUCEHM'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M7,7h10v3l4,-4 -4,-4v3H5v6h2V7zM17,17H7v-3l-4,4 4,4v-3h12v-6h-2v4z" />
</vector>
AYRA_WVPMEUCEHM

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_queue.xml)"
cat > app/src/main/res/drawable/ic_widget_queue.xml <<'AYRA_GGVJSPADAS'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M15,6H3v2h12V6zM15,10H3v2h12v-2zM3,16h8v-2H3v2zM17,6v8.18C16.69,14.07 16.35,14 16,14c-1.66,0 -3,1.34 -3,3s1.34,3 3,3 3,-1.34 3,-3V8h3V6h-5z" />
</vector>
AYRA_GGVJSPADAS

mkdir -p "$(dirname app/src/main/res/drawable/widget_card_background.xml)"
cat > app/src/main/res/drawable/widget_card_background.xml <<'AYRA_TSPHTTZWYA'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/widget_card" />
    <corners android:radius="24dp" />
</shape>
AYRA_TSPHTTZWYA

mkdir -p "$(dirname app/src/main/res/drawable/widget_art_placeholder.xml)"
cat > app/src/main/res/drawable/widget_art_placeholder.xml <<'AYRA_DCKIYPKYAF'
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
AYRA_DCKIYPKYAF

mkdir -p "$(dirname app/src/main/res/values/widget_colors.xml)"
cat > app/src/main/res/values/widget_colors.xml <<'AYRA_DBYLOWBOAG'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F7FFFFFF</color>
    <color name="widget_text_primary">#FF17171B</color>
    <color name="widget_text_secondary">#FF63636B</color>
    <color name="widget_icon">#FF17171B</color>
    <color name="widget_ripple">#2417171B</color>
    <color name="widget_art_placeholder">#1F17171B</color>
</resources>
AYRA_DBYLOWBOAG

mkdir -p "$(dirname app/src/main/res/values-night/widget_colors.xml)"
cat > app/src/main/res/values-night/widget_colors.xml <<'AYRA_TFPKZISMJK'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F21C1C1E</color>
    <color name="widget_text_primary">#FFFFFFFF</color>
    <color name="widget_text_secondary">#FFB0B0B8</color>
    <color name="widget_icon">#FFFFFFFF</color>
    <color name="widget_ripple">#33FFFFFF</color>
    <color name="widget_art_placeholder">#33FFFFFF</color>
</resources>
AYRA_TFPKZISMJK

mkdir -p "$(dirname app/src/main/res/values/widget_strings.xml)"
cat > app/src/main/res/values/widget_strings.xml <<'AYRA_SCHAJSYLMG'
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
AYRA_SCHAJSYLMG

mkdir -p "$(dirname app/src/main/res/xml/music_widget_info.xml)"
cat > app/src/main/res/xml/music_widget_info.xml <<'AYRA_RMAWJICFFO'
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
AYRA_RMAWJICFFO

mkdir -p "$(dirname app/src/main/res/xml/music_widget_wide_info.xml)"
cat > app/src/main/res/xml/music_widget_wide_info.xml <<'AYRA_KFYZFVXPMB'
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
AYRA_KFYZFVXPMB

mkdir -p "$(dirname app/src/main/java/me/ayra/music/MusicPlaybackService.kt)"
cat > app/src/main/java/me/ayra/music/MusicPlaybackService.kt <<'AYRA_ZREHWCXALD'
package me.ayra.music

import android.app.PendingIntent
import android.content.Intent
import android.os.Bundle
import androidx.media3.common.C
import androidx.media3.common.AudioAttributes
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Custom session commands the app uses to drive the sleep timer inside the service. */
object SleepTimer {
    const val ACTION_SET = "me.ayra.music.SLEEP_TIMER_SET"
    const val ACTION_CANCEL = "me.ayra.music.SLEEP_TIMER_CANCEL"

    /** Minutes to run; 0 or less means "stop at the end of the current track". */
    const val ARG_MINUTES = "minutes"

    fun command(action: String): SessionCommand = SessionCommand(action, Bundle.EMPTY)
}

class MusicPlaybackService : MediaSessionService() {
    private var mediaSession: MediaSession? = null
    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var sleepTimerJob: Job? = null
    private var sleepAtEndOfTrack = false

    override fun onCreate() {
        super.onCreate()
        val player = createSessionPlayer()
        mediaSession = MediaSession.Builder(this, player)
            .setSessionActivity(playerActivityPendingIntent())
            .setCallback(playbackSessionCallback())
            .build()
        me.ayra.music.widget.WidgetSync.attach(this, player)
        player.addListener(
            object : Player.Listener {
                override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                    if (!playWhenReady &&
                        sleepAtEndOfTrack &&
                        reason == Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM
                    ) {
                        clearSleepTimer()
                    }
                }

                override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                    // The track ended before the scheduled pause landed: stop on the boundary.
                    if (sleepAtEndOfTrack && reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) {
                        mediaSession?.player?.pause()
                        clearSleepTimer()
                    }
                }
            },
        )
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = mediaSession

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        if (me.ayra.music.util.MusicPreferences(this).loadStopOnTaskRemoved()) {
            player?.stop()
            stopSelf()
            return
        }
        if (player == null || !player.playWhenReady) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        clearSleepTimer()
        serviceScope.cancel()
        mediaSession?.run {
            player.release()
            release()
        }
        mediaSession = null
        super.onDestroy()
    }

    private fun setSleepTimer(minutes: Int) {
        val player = mediaSession?.player ?: return
        clearSleepTimer()
        if (minutes <= 0) {
            sleepAtEndOfTrack = true
            val remaining = player.duration - player.currentPosition
            if (remaining > 0L) {
                sleepTimerJob =
                    serviceScope.launch {
                        delay(remaining)
                        sleepTimerJob = null
                        if (sleepAtEndOfTrack) {
                            mediaSession?.player?.pause()
                            sleepAtEndOfTrack = false
                        }
                    }
            }
            return
        }
        sleepTimerJob =
            serviceScope.launch {
                delay(minutes.coerceIn(1, 24 * 60).toLong() * 60_000L)
                mediaSession?.player?.pause()
                sleepTimerJob = null
            }
    }

    private fun clearSleepTimer() {
        sleepTimerJob?.cancel()
        sleepTimerJob = null
        sleepAtEndOfTrack = false
    }

    private fun playerActivityPendingIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .putExtra(EXTRA_OPEN_FULLSCREEN_PLAYER, true)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    @UnstableApi
    private fun playbackSessionCallback(): MediaSession.Callback {
        return object : MediaSession.Callback {
            override fun onPlaybackResumption(
                mediaSession: MediaSession,
                controller: MediaSession.ControllerInfo,
                isForPlayback: Boolean,
            ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
                return Futures.immediateFuture(emptyResumptionItems())
            }

            override fun onCustomCommand(
                session: MediaSession,
                controller: MediaSession.ControllerInfo,
                customCommand: SessionCommand,
                args: Bundle,
            ): ListenableFuture<SessionResult> {
                return when (customCommand.customAction) {
                    SleepTimer.ACTION_SET -> {
                        setSleepTimer(args.getInt(SleepTimer.ARG_MINUTES, 0))
                        Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                    }

                    SleepTimer.ACTION_CANCEL -> {
                        clearSleepTimer()
                        Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                    }

                    else -> Futures.immediateFuture(SessionResult(SessionResult.RESULT_ERROR_NOT_SUPPORTED))
                }
            }

            @Deprecated("Media3 calls the overload with isForPlayback on current versions")
            override fun onPlaybackResumption(
                mediaSession: MediaSession,
                controller: MediaSession.ControllerInfo,
            ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
                return Futures.immediateFuture(emptyResumptionItems())
            }
        }
    }

    @UnstableApi
    private fun emptyResumptionItems(): MediaSession.MediaItemsWithStartPosition {
        return MediaSession.MediaItemsWithStartPosition(
            emptyList<MediaItem>(),
            C.INDEX_UNSET,
            C.TIME_UNSET,
        )
    }

    private fun createSessionPlayer(): Player {
        val preferences = me.ayra.music.util.MusicPreferences(this)
        return if (BuildConfig.IS_VGM_BUILD) {
            HybridPlayer(this).apply {
                shuffleModeEnabled = preferences.loadShuffleEnabled()
                repeatMode = preferences.loadRepeatMode()
            }
        } else {
            ExoPlayer.Builder(this)
                .setMediaSourceFactory(me.ayra.music.ytm.createYtmMediaSourceFactory(this))
                .build().apply {
                setAudioAttributes(musicAudioAttributes(), true)
                setPlaybackSpeed(preferences.loadPlaybackSpeed())
                shuffleModeEnabled = preferences.loadShuffleEnabled()
                repeatMode = preferences.loadRepeatMode()
            }
        }
    }

    private fun musicAudioAttributes(): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
}
AYRA_ZREHWCXALD

mkdir -p "$(dirname app/src/main/java/me/ayra/music/MainActivity.kt)"
cat > app/src/main/java/me/ayra/music/MainActivity.kt <<'AYRA_OFYGIWSGZP'
package me.ayra.music

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.database.Cursor
import android.media.AudioManager
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.net.toUri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionToken
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import me.ayra.music.data.CustomPlaylistEntity
import me.ayra.music.data.CustomPlaylistTrackEntity
import me.ayra.music.data.FavoriteEntity
import me.ayra.music.data.FavoriteItemEntity
import me.ayra.music.data.LibraryDao
import me.ayra.music.data.LibraryDatabase
import me.ayra.music.data.LibrarySource
import me.ayra.music.data.ScannedTrack
import me.ayra.music.data.TrackSnapshot
import me.ayra.music.data.TrackStatsEntity
import me.ayra.music.data.toAudioInfo
import me.ayra.music.data.toEntity
import me.ayra.music.data.toSnapshot
import me.ayra.music.data.toTrack
import me.ayra.music.data.toVgmMetadata
import me.ayra.music.lyrics.Lyrics
import me.ayra.music.lyrics.LyricsRepository
import me.ayra.music.ui.home.HomeTab
import me.ayra.music.ui.home.MainScreen
import me.ayra.music.ui.navigation.MainRoute
import me.ayra.music.ui.navigation.isMainTab
import me.ayra.music.ui.navigation.rememberMusicNavigator
import me.ayra.music.ui.player.PlayerSheet
import me.ayra.music.ui.theme.MusicTheme
import me.ayra.music.ui.theme.ThemeMode
import me.ayra.music.ui.settings.AppUpdateBannerState
import me.ayra.music.ui.settings.AppUpdateDialog
import me.ayra.music.ui.settings.AppUpdateInfo
import me.ayra.music.ui.settings.AppUpdateRepository
import me.ayra.music.ui.settings.LocalAppUpdateBannerState
import me.ayra.music.util.AppEvents
import me.ayra.music.util.MusicPreferences
import me.ayra.music.ytm.YtmFeature
import me.ayra.music.ytm.YtmPlaybackMetadata
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Locale

const val EXTRA_OPEN_FULLSCREEN_PLAYER = "me.ayra.music.extra.OPEN_FULLSCREEN_PLAYER"
val MINI_PLAYER_HEIGHT = 70.dp

class MainActivity : ComponentActivity() {
    private var openPlayerRequest by mutableIntStateOf(0)
    private var openViewUri by mutableStateOf<Uri?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        consumeOpenPlayerIntent(intent)
        enableEdgeToEdge()
        // For legacy SDK < 23, manually set statusbar color based on app theme settings
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            val preferences = MusicPreferences(this)
            val themeMode = ThemeMode.entries.firstOrNull { it.name == preferences.loadThemeMode() } ?: ThemeMode.Auto
            val isDarkTheme =
                when (themeMode) {
                    ThemeMode.Auto -> {
                        resources.configuration.uiMode and
                            android.content.res.Configuration.UI_MODE_NIGHT_MASK ==
                            android.content.res.Configuration.UI_MODE_NIGHT_YES
                    }

                    ThemeMode.Light -> {
                        false
                    }

                    ThemeMode.Dark -> {
                        true
                    }
                }
            window.statusBarColor = if (isDarkTheme) 0xFF121212.toInt() else 0xFFFFFFFF.toInt()
        }
        setContent {
            val preferences = remember(this) { MusicPreferences(this) }
            var themeMode by remember {
                mutableStateOf(
                    ThemeMode.entries.firstOrNull { it.name == preferences.loadThemeMode() } ?: ThemeMode.Auto,
                )
            }
            var themeColorSeed by remember { mutableStateOf(preferences.loadThemeColorSeed()) }
            var amoledMode by remember { mutableStateOf(preferences.loadAmoledMode()) }
            MusicTheme(
                themeMode = themeMode,
                themeColorSeed = themeColorSeed,
                amoledMode = amoledMode,
                onThemeModeChange = {
                    themeMode = it
                    preferences.saveThemeMode(it.name)
                },
                onThemeColorSeedChange = {
                    themeColorSeed = it
                    preferences.saveThemeColorSeed(it)
                },
                onAmoledModeChange = {
                    amoledMode = it
                    preferences.saveAmoledMode(it)
                },
            ) {
                MusicApp(
                    openPlayerRequest = openPlayerRequest,
                    openViewUri = openViewUri,
                    onOpenViewUriConsumed = { openViewUri = null },
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeOpenPlayerIntent(intent)
    }

    @SuppressLint("RestrictedApi")
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        AppEvents.buttonPressed(
            AppEvents.CapturedButton(
                keyCode = event.keyCode,
                scanCode = event.scanCode,
            ),
        )
        return super.dispatchKeyEvent(event)
    }

    @Deprecated("Deprecated in Java")
    override fun onKeyDown(
        keyCode: Int,
        event: android.view.KeyEvent?,
    ): Boolean {
        // Fire event for settings screen to capture button
        me.ayra.music.util.AppEvents
            .buttonPressed(AppEvents.CapturedButton(event?.keyCode ?: return true, event.scanCode))

        // Handle fullscreen player buttons if custom buttons are enabled
        val preferences = MusicPreferences(this)
        if (preferences.loadCustomButtonsEnabled()) {
            // Handle button actions based on settings
        }

        return super.onKeyDown(keyCode, event)
    }

    private fun consumeOpenPlayerIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_OPEN_FULLSCREEN_PLAYER, false) == true) {
            openPlayerRequest += 1
            intent.removeExtra(EXTRA_OPEN_FULLSCREEN_PLAYER)
        }
        if (intent?.action == Intent.ACTION_VIEW) {
            intent.data?.let { uri ->
                openViewUri = uri
                openPlayerRequest += 1
            }
        }
    }
}

data class Track(
    val id: Long,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val uri: Uri,
    val albumId: Long,
    val folder: String,
    val trackNumber: Int = 0,
    val discNumber: Int = 0,
    val year: Int = 0,
    val dateAddedMs: Long = 0L,
    val audioInfo: AudioInfo? = null,
    val artworkUri: Uri? = null,
    val path: String? = null,
) {
    val albumArtUri: Uri?
        get() =
            artworkUri ?: albumId.takeIf { it != 0L }?.let {
                ContentUris.withAppendedId("content://media/external/audio/albumart".toUri(), it)
            }
}

data class AudioInfo(
    val trackId: Long,
    val codec: String?,
    val sampleRate: Int?,
    val bitDepth: Int?,
    val bitrate: Int?,
    val channels: Int?,
)

data class AlbumGroup(
    val id: Long,
    val title: String,
    val artist: String,
    val tracks: List<Track>,
)

data class ArtistGroup(
    val name: String,
    val albums: Int,
    val tracks: List<Track>,
)

data class FolderGroup(
    val name: String,
    val path: String,
    val tracks: List<Track>,
)

data class PlaylistGroup(
    val id: String,
    val title: String,
    val tracks: List<Track>,
    val artwork: Uri?,
    val createdAt: Long = 0L,
)

data class TrackStats(
    val trackId: Long,
    val playCount: Int = 0,
    val lastPlayed: Long = 0L,
    val skipCount: Int = 0,
)

data class FavoriteItem(
    val type: String,
    val key: String,
    val addedAt: Long,
)

object FavoriteType {
    const val Track = "track"
    const val Artist = "artist"
    const val Folder = "folder"
    const val Album = "album"
    const val Playlist = "playlist"
    const val YtmTrack = "ytm_track"
    const val YtmAlbum = "ytm_album"
    const val YtmArtist = "ytm_artist"
    const val YtmPlaylist = "ytm_playlist"
}

data class LibraryState(
    val loading: Boolean = false,
    val scanning: Boolean = false,
    val permissionGranted: Boolean = false,
    val allTracks: List<Track> = emptyList(),
    val tracks: List<Track> = emptyList(),
    val favorites: Set<Long> = emptySet(),
    val favoriteItems: List<FavoriteItem> = emptyList(),
    val playlists: List<PlaylistGroup> = emptyList(),
    val trackStats: Map<Long, TrackStats> = emptyMap(),
    val hiddenFolders: Set<String> = emptySet(),
    val error: String? = null,
) {
    val favoriteTracks: List<Track> get() = tracks.filter { it.id in favorites }

    fun isFavoriteItem(
        type: String,
        key: String,
    ): Boolean = favoriteItems.any { it.type == type && it.key == key }

    val albums: List<AlbumGroup>
        get() =
            tracks
                .groupBy { it.albumId }
                .map { (_, items) -> AlbumGroup(items.first().albumId, items.first().album, items.first().artist, items) }
                .sortedBy { it.title.lowercase(Locale.getDefault()) }
    val artists: List<ArtistGroup>
        get() =
            tracks
                .groupBy { it.artist.ifBlank { "Unknown artist" } }
                .map { (name, items) -> ArtistGroup(name, items.map { it.albumId }.distinct().size, items) }
                .sortedBy { it.name.lowercase(Locale.getDefault()) }
    val folders: List<FolderGroup>
        get() =
            tracks
                .groupBy { it.folder.ifBlank { "Unknown folder" } }
                .map { (path, items) -> FolderGroup(path.substringAfterLast('/').ifBlank { path }, path, items) }
                .sortedBy { it.path.lowercase(Locale.getDefault()) }
    val allFolders: List<FolderGroup>
        get() =
            allTracks
                .groupBy { it.folder.ifBlank { "Unknown folder" } }
                .map { (path, items) -> FolderGroup(path.substringAfterLast('/').ifBlank { path }, path, items) }
                .sortedBy { it.path.lowercase(Locale.getDefault()) }
}

data class PlayerState(
    val currentTrack: Track? = null,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val durationMs: Long = 0L,
    val positionMs: Long = 0L,
    val bufferedPositionMs: Long = 0L,
    val shuffle: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    val queue: List<Track> = emptyList(),
    val lyrics: Lyrics? = null,
    val lyricsLoading: Boolean = false,
    val sleepTimerRemainingMs: Long = 0L,
    val sleepTimerEndOfTrack: Boolean = false,
)

class MusicViewModel(
    application: Application,
) : AndroidViewModel(application) {
    private val libraryScanner = LibraryScanner(application)
    private val lyricsRepository = LyricsRepository(application)
    private val preferences = MusicPreferences(application)
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var restoredTrack = false
    private var lastSavedTrackId = -1L
    private var loadingLyricsTrackId: Long? = null
    private var loadedLyricsTrackId: Long? = null
    private var pendingExternalUri: Uri? = null
    private val ytmMetadataByTrackId = mutableMapOf<Long, YtmPlaybackMetadata>()
    private val ytmMetadataObserver: (YtmPlaybackMetadata) -> Unit = { metadata ->
        viewModelScope.launch(Dispatchers.Main.immediate) {
            applyYtmPlaybackMetadata(metadata)
        }
    }
    private val settingsListener =
        SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            when (key) {
                MusicPreferences.KEY_PLAYBACK_SPEED -> controller?.setPlaybackSpeed(preferences.loadPlaybackSpeed())
                MusicPreferences.KEY_HIDDEN_FOLDERS -> applyHiddenFolders()
            }
        }

    private val _library = MutableStateFlow(LibraryState())
    val library: StateFlow<LibraryState> = _library.asStateFlow()

    private val _playerState = MutableStateFlow(PlayerState())
    val playerState: StateFlow<PlayerState> = _playerState.asStateFlow()

    private val rescanLibraryObserver: (Unit) -> Unit = {
        viewModelScope.launch(Dispatchers.Main) {
            loadLibrary(_library.value.permissionGranted)
        }
    }

    init {
        preferences.registerSettingsListener(settingsListener)
        AppEvents.ytmPlaybackMetadata += ytmMetadataObserver
        me.ayra.music.widget.FavoriteSync.register(application) {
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
        AppEvents.rescanLibrary += rescanLibraryObserver
        connectController(application)
        viewModelScope.launch {
            while (true) {
                publishPlayerState()
                pauseIfVolumeZero(application)
                tickSleepTimer()
                delay(500)
            }
        }
    }

    private fun connectController(context: Context) {
        val sessionToken = SessionToken(context, ComponentName(context, MusicPlaybackService::class.java))
        controllerFuture =
            MediaController.Builder(context, sessionToken).buildAsync().also { future ->
                future.addListener(
                    {
                        val connectedController = runCatching { future.get() }.getOrNull() ?: return@addListener
                        controller =
                            connectedController.also { mediaController ->
                                mediaController.setPlaybackSpeed(preferences.loadPlaybackSpeed())
                                mediaController.shuffleModeEnabled = preferences.loadShuffleEnabled()
                                mediaController.repeatMode = preferences.loadRepeatMode()
                                mediaController.addListener(
                                    object : Player.Listener {
                                        override fun onIsPlayingChanged(isPlaying: Boolean) = publishPlayerState()

                                        override fun onPlayWhenReadyChanged(
                                            playWhenReady: Boolean,
                                            reason: Int,
                                        ) = publishPlayerState()

                                        override fun onMediaItemTransition(
                                            mediaItem: MediaItem?,
                                            reason: Int,
                                        ) = publishPlayerState()

                                        override fun onPlaybackStateChanged(playbackState: Int) = publishPlayerState()

                                        override fun onPlaybackSuppressionReasonChanged(playbackSuppressionReason: Int) =
                                            publishPlayerState()

                                        override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) {
                                            preferences.saveShuffleEnabled(shuffleModeEnabled)
                                            publishPlayerState()
                                        }

                                        override fun onRepeatModeChanged(repeatMode: Int) {
                                            preferences.saveRepeatMode(repeatMode)
                                            publishPlayerState()
                                        }
                                    },
                                )
                            }
                        restoreOrSyncPlayerQueue(_library.value.tracks)
                        pendingExternalUri?.let { uri ->
                            pendingExternalUri = null
                            playExternalUri(uri)
                        }
                        publishPlayerState()
                    },
                    ContextCompat.getMainExecutor(context),
                )
            }
    }

    private var sleepTimerDeadlineMs = 0L
    private var sleepTimerEndOfTrack = false
    private var sleepTimerEndOfTrackIndex = -1
    private var sleepTimerAwaitingPlay = false

    fun setSleepTimer(minutes: Int) {
        val player = controller ?: return
        sleepTimerEndOfTrack = minutes <= 0
        sleepTimerAwaitingPlay = sleepTimerEndOfTrack && !player.playWhenReady
        sleepTimerEndOfTrackIndex = if (sleepTimerEndOfTrack) player.currentMediaItemIndex else -1
        sleepTimerDeadlineMs =
            if (sleepTimerEndOfTrack) 0L else SystemClock.elapsedRealtime() + minutes * 60_000L
        val args = Bundle().apply { putInt(SleepTimer.ARG_MINUTES, minutes.coerceAtLeast(0)) }
        player.sendCustomCommand(SleepTimer.command(SleepTimer.ACTION_SET), args)
        publishSleepTimer()
    }

    fun cancelSleepTimer() {
        controller?.sendCustomCommand(SleepTimer.command(SleepTimer.ACTION_CANCEL), Bundle.EMPTY)
        sleepTimerDeadlineMs = 0L
        sleepTimerEndOfTrack = false
        sleepTimerEndOfTrackIndex = -1
        sleepTimerAwaitingPlay = false
        publishSleepTimer()
    }

    private fun tickSleepTimer() {
        val player = controller ?: return
        if (sleepTimerEndOfTrack) {
            if (sleepTimerAwaitingPlay) {
                if (player.playWhenReady) sleepTimerAwaitingPlay = false
                return
            }
            val ended =
                !player.playWhenReady ||
                    player.currentMediaItemIndex != sleepTimerEndOfTrackIndex ||
                    player.playbackState == Player.STATE_ENDED
            if (ended) cancelSleepTimer()
            return
        }
        if (sleepTimerDeadlineMs == 0L) return
        if (SystemClock.elapsedRealtime() >= sleepTimerDeadlineMs) {
            sleepTimerDeadlineMs = 0L
            publishSleepTimer()
            return
        }
        publishSleepTimer()
    }

    private fun publishSleepTimer() {
        val remaining =
            if (sleepTimerDeadlineMs == 0L) {
                0L
            } else {
                (sleepTimerDeadlineMs - SystemClock.elapsedRealtime()).coerceAtLeast(0L)
            }
        _playerState.update {
            it.copy(
                sleepTimerRemainingMs = remaining,
                sleepTimerEndOfTrack = sleepTimerEndOfTrack,
            )
        }
    }

    private val _importResult = MutableSharedFlow<Boolean>()
    val importResult: SharedFlow<Boolean> = _importResult.asSharedFlow()

    fun loadLibrary(permissionGranted: Boolean) {
        _library.update {
            it.copy(
                permissionGranted = permissionGranted,
                loading = permissionGranted,
                scanning = permissionGranted,
                error = null,
            )
        }
        viewModelScope.launch {
            var activeSnapshot = emptyList<TrackSnapshot>()
            runCatching { libraryScanner.loadCachedLibrary() }
                .onSuccess { cached ->
                    activeSnapshot = cached.snapshot
                    val hiddenFolders = preferences.loadHiddenFolders()
                    val visibleTracks = cached.tracks.filterVisible(hiddenFolders)
                    _library.update {
                        it.copy(
                            loading = permissionGranted && cached.tracks.isEmpty(),
                            allTracks = cached.tracks,
                            tracks = visibleTracks,
                            favorites = cached.favorites,
                            favoriteItems = cached.favoriteItems,
                            playlists = libraryScanner.buildPlaylists(visibleTracks),
                            trackStats = cached.trackStats,
                            hiddenFolders = hiddenFolders,
                            error = null,
                        )
                    }
                    restoreOrSyncPlayerQueue(visibleTracks)
                }
            if (!permissionGranted) {
                _library.update { it.copy(loading = false, scanning = false) }
                return@launch
            }

            runCatching {
                libraryScanner.refreshLibrary { partial ->
                    if (partial.tracks.isNotEmpty()) {
                        withContext(Dispatchers.Main.immediate) {
                            val mergedPartial = partial.mergeWithActiveLibrary(_library.value.allTracks, activeSnapshot)
                            if (mergedPartial.snapshot == activeSnapshot) return@withContext
                            activeSnapshot = mergedPartial.snapshot
                            val hiddenFolders = preferences.loadHiddenFolders()
                            val visibleTracks = mergedPartial.tracks.filterVisible(hiddenFolders)
                            _library.update {
                                it.copy(
                                    loading = false,
                                    allTracks = mergedPartial.tracks,
                                    tracks = visibleTracks,
                                    favorites = mergedPartial.favorites,
                                    favoriteItems = mergedPartial.favoriteItems,
                                    playlists = libraryScanner.buildPlaylists(visibleTracks),
                                    trackStats = mergedPartial.trackStats,
                                    hiddenFolders = hiddenFolders,
                                    error = null,
                                )
                            }
                            restoreOrSyncPlayerQueue(visibleTracks)
                        }
                    }
                }
            }.onSuccess { refreshed ->
                if (refreshed.snapshot == activeSnapshot) {
                    _library.update { it.copy(loading = false, scanning = false, error = null) }
                    return@onSuccess
                }
                val hiddenFolders = preferences.loadHiddenFolders()
                val visibleTracks = refreshed.tracks.filterVisible(hiddenFolders)
                _library.update {
                    it.copy(
                        loading = false,
                        scanning = false,
                        allTracks = refreshed.tracks,
                        tracks = visibleTracks,
                        favorites = refreshed.favorites,
                        favoriteItems = refreshed.favoriteItems,
                        playlists = libraryScanner.buildPlaylists(visibleTracks),
                        trackStats = refreshed.trackStats,
                        hiddenFolders = hiddenFolders,
                        error = null,
                    )
                }
                restoreOrSyncPlayerQueue(visibleTracks)
            }.onFailure { throwable ->
                _library.update { it.copy(loading = false, scanning = false, error = throwable.message ?: "Unable to load music") }
            }
        }
    }

    fun rescanLibrary() {
        loadLibrary(_library.value.permissionGranted)
    }

    fun setHiddenFolders(folders: Set<String>) {
        preferences.saveHiddenFolders(folders)
        applyHiddenFolders()
    }

    fun playTrack(
        track: Track,
        queue: List<Track>,
    ) {
        val player = controller ?: return
        if (queue.isEmpty()) return
        preferences.saveLastTrackId(track.id)
        saveLastQueue(queue)
        lastSavedTrackId = track.id
        val startIndex = queue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        player.setMediaItems(queue.map { it.toMediaItem() }, startIndex, 0L)
        player.prepare()
        player.play()
        recordTrackPlayed(track.id)
        _playerState.update { it.copy(queue = queue) }
        publishPlayerState()
    }

    fun playExternalUri(uri: Uri) {
        val player =
            controller ?: run {
                pendingExternalUri = uri
                return
            }
        val track = getApplication<Application>().trackFromExternalUri(uri)
        player.setMediaItem(track.toMediaItem())
        player.prepare()
        player.play()
        _playerState.update { it.copy(queue = listOf(track), currentTrack = track) }
        publishPlayerState()
    }

    fun playYtmTrack(
        song: me.ayra.music.ytm.YtmSong,
        queue: List<me.ayra.music.ytm.YtmSong> = listOf(song),
    ): Boolean {
        val context = getApplication<Application>()
        if (!me.ayra.music.ytm.YtmFeature
                .isEnabled(context)
        ) {
            return false
        }
        val player = controller ?: return false
        val ytmTracks = queue.map { it.toLocalTrack() }
        val startIndex = queue.indexOfFirst { it.id == song.id }.coerceAtLeast(0)
        player.setMediaItems(ytmTracks.map { it.toMediaItem() }, startIndex, 0L)
        player.prepare()
        player.play()
        _playerState.update { it.copy(queue = ytmTracks, currentTrack = ytmTracks.getOrNull(startIndex)) }
        publishPlayerState()
        return true
    }

    fun togglePlayPause() {
        val player = controller ?: return
        if (player.mediaItemCount == 0) return
        if (player.isPlaying) player.pause() else player.play()
        publishPlayerState()
    }

    fun previous() {
        val player = controller ?: return
        if (player.mediaItemCount == 0) return
        _playerState.value.currentTrack
            ?.id
            ?.let(::recordTrackSkipped)
        if (player.hasPreviousMediaItem()) {
            player.seekToPreviousMediaItem()
        } else {
            player.seekTo(player.mediaItemCount - 1, 0L)
        }
        publishPlayerState()
    }

    fun next() {
        val player = controller ?: return
        if (player.mediaItemCount == 0) return
        _playerState.value.currentTrack
            ?.id
            ?.let(::recordTrackSkipped)
        if (player.hasNextMediaItem()) {
            player.seekToNextMediaItem()
        } else {
            player.seekTo(0, 0L)
        }
        publishPlayerState()
    }

    fun seekTo(positionMs: Long) {
        val player = controller ?: return
        player.seekTo(positionMs)
        publishPlayerState()
    }

    fun toggleShuffle() {
        val player = controller ?: return
        val enabled = !player.shuffleModeEnabled
        player.shuffleModeEnabled = enabled
        preferences.saveShuffleEnabled(enabled)
        _playerState.update { it.copy(shuffle = enabled) }
    }

    private fun applyYtmPlaybackMetadata(metadata: YtmPlaybackMetadata) {
        val trackId = stableYtmTrackId(metadata.videoId)
        ytmMetadataByTrackId[trackId] = metadata
        var updatedTrack: Track? = null
        _playerState.update { state ->
            val updatedQueue =
                state.queue.map { track ->
                    if (track.id == trackId) {
                        track.withYtmMetadata(metadata).also { updatedTrack = it }
                    } else {
                        track
                    }
                }
            state.copy(
                queue = updatedQueue,
                currentTrack = state.currentTrack?.takeIf { it.id != trackId } ?: updatedTrack ?: state.currentTrack,
            )
        }
    }

    private fun recordTrackPlayed(trackId: Long) {
        val now = System.currentTimeMillis()
        _library.update { state ->
            val current = state.trackStats[trackId] ?: TrackStats(trackId)
            state.copy(trackStats = state.trackStats + (trackId to current.copy(playCount = current.playCount + 1, lastPlayed = now)))
        }
        viewModelScope.launch {
            libraryScanner.recordTrackPlayed(trackId, now)
        }
    }

    private fun recordTrackSkipped(trackId: Long) {
        _library.update { state ->
            val current = state.trackStats[trackId] ?: TrackStats(trackId)
            state.copy(trackStats = state.trackStats + (trackId to current.copy(skipCount = current.skipCount + 1)))
        }
        viewModelScope.launch {
            libraryScanner.recordTrackSkipped(trackId)
        }
    }

    private fun pauseIfVolumeZero(context: Context) {
        val player = controller ?: return
        if (!preferences.loadPauseWhenVolumeZero() || !player.isPlaying) return
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        if (audioManager.getStreamVolume(AudioManager.STREAM_MUSIC) == 0) {
            player.pause()
        }
    }

    private fun applyHiddenFolders() {
        val hiddenFolders = preferences.loadHiddenFolders()
        _library.update { state ->
            val sourceTracks = state.allTracks.ifEmpty { state.tracks }
            val tracks = sourceTracks.filterVisible(hiddenFolders)
            state.copy(
                allTracks = sourceTracks,
                tracks = tracks,
                playlists = libraryScanner.buildPlaylists(tracks),
                hiddenFolders = hiddenFolders,
            )
        }
    }

    fun toggleRepeat() {
        val player = controller ?: return
        val repeatMode =
            when (player.repeatMode) {
                Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
                Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
                else -> Player.REPEAT_MODE_OFF
            }
        player.repeatMode = repeatMode
        preferences.saveRepeatMode(repeatMode)
        _playerState.update { it.copy(repeatMode = repeatMode) }
    }

    fun toggleFavorite(trackId: Long) {
        toggleFavoriteItem(FavoriteType.Track, trackId.toString())
    }

    fun toggleYtmLike(videoId: String): Boolean {
        val context = getApplication<Application>()
        val accountRepository =
            me.ayra.music.ytm
                .YtmAccountRepository(context)
        val cookie = accountRepository.getSelectedAccount()?.cookie.orEmpty()
        if (cookie.isBlank()) return false

        viewModelScope.launch(Dispatchers.IO) {
            val repo =
                me.ayra.music.ytm
                    .YtmRepository(context)
            val isLiked = repo.isVideoLiked(videoId, cookie)
            if (isLiked) {
                repo.removeFromLiked(videoId, cookie)
            } else {
                repo.addToLiked(videoId, cookie)
            }
        }
        return true
    }

    fun toggleFavoriteItem(
        type: String,
        key: String,
    ) {
        var favoriteNow = false
        val normalizedKey = key.trim()
        if (normalizedKey.isEmpty()) return
        _library.update { state ->
            val exists = state.favoriteItems.any { it.type == type && it.key == normalizedKey }
            favoriteNow = !exists
            val updatedItems =
                if (exists) {
                    state.favoriteItems.filterNot { it.type == type && it.key == normalizedKey }
                } else {
                    listOf(FavoriteItem(type, normalizedKey, System.currentTimeMillis())) + state.favoriteItems
                }
            val favorites =
                if (type == FavoriteType.Track) {
                    val trackId = normalizedKey.toLongOrNull()
                    when {
                        trackId == null -> state.favorites
                        favoriteNow -> state.favorites + trackId
                        else -> state.favorites - trackId
                    }
                } else {
                    state.favorites
                }
            state.copy(favorites = favorites, favoriteItems = updatedItems)
        }
        viewModelScope.launch {
            libraryScanner.setFavoriteItem(type, normalizedKey, favoriteNow)
            me.ayra.music.widget.MusicWidgetProvider.refreshAll(getApplication())
        }
    }

    fun createPlaylist(
        name: String,
        tracks: List<Track>,
    ) {
        val normalizedName = name.trim()
        if (normalizedName.isEmpty()) return
        viewModelScope.launch {
            libraryScanner.createPlaylist(normalizedName, tracks)
            val visibleTracks = _library.value.tracks
            _library.update { state ->
                state.copy(playlists = libraryScanner.buildPlaylists(visibleTracks))
            }
        }
    }

    fun addTracksToPlaylist(
        playlistId: String,
        tracks: List<Track>,
    ) {
        if (tracks.isEmpty()) return
        viewModelScope.launch {
            libraryScanner.addTracksToPlaylist(playlistId, tracks)
            val visibleTracks = _library.value.tracks
            _library.update { state ->
                state.copy(playlists = libraryScanner.buildPlaylists(visibleTracks))
            }
        }
    }

    fun renamePlaylist(
        playlistId: String,
        name: String,
    ) {
        val normalizedName = name.trim()
        if (normalizedName.isEmpty()) return
        viewModelScope.launch {
            libraryScanner.renamePlaylist(playlistId, normalizedName)
            val visibleTracks = _library.value.tracks
            _library.update { state ->
                state.copy(playlists = libraryScanner.buildPlaylists(visibleTracks))
            }
        }
    }

    fun deletePlaylists(playlistIds: List<String>) {
        val customPlaylistIds = playlistIds.filter { it.startsWith("custom-") }.distinct()
        if (customPlaylistIds.isEmpty()) return
        viewModelScope.launch {
            libraryScanner.deletePlaylists(customPlaylistIds)
            val visibleTracks = _library.value.tracks
            _library.update { state ->
                val deleted = customPlaylistIds.toSet()
                state.copy(
                    playlists = libraryScanner.buildPlaylists(visibleTracks),
                    favoriteItems = state.favoriteItems.filterNot { it.type == FavoriteType.Playlist && it.key in deleted },
                )
            }
        }
    }

    fun deleteTracksPermanently(tracks: List<Track>) {
        if (tracks.isEmpty()) return
        viewModelScope.launch {
            libraryScanner.deleteTracksPermanently(tracks)
            _library.update { state ->
                val deletedIds = tracks.mapTo(mutableSetOf()) { it.id }
                val updatedTracks = state.tracks.filterNot { it.id in deletedIds }
                state.copy(
                    tracks = updatedTracks,
                    favorites = state.favorites - deletedIds,
                    favoriteItems = state.favoriteItems.filterNot { it.type == FavoriteType.Track && it.key.toLongOrNull() in deletedIds },
                    playlists = libraryScanner.buildPlaylists(updatedTracks),
                )
            }
        }
    }

    fun addTracksToCurrentQueue(tracks: List<Track>) {
        val player = controller ?: return
        if (tracks.isEmpty()) return
        val currentQueue = _playerState.value.queue
        val existingIds = currentQueue.mapTo(mutableSetOf()) { it.id }
        val newTracks = tracks.filter { existingIds.add(it.id) }
        if (newTracks.isEmpty()) return
        val updatedQueue = currentQueue + newTracks
        player.addMediaItems(newTracks.map { it.toMediaItem() })
        saveLastQueue(updatedQueue)
        _playerState.update { it.copy(queue = updatedQueue) }
        publishPlayerState()
    }

    fun replaceCurrentQueue(tracks: List<Track>) {
        val player = controller ?: return
        if (tracks.isEmpty()) return
        player.setMediaItems(tracks.map { it.toMediaItem() }, 0, 0L)
        player.prepare()
        player.play()
        saveLastQueue(tracks)
        tracks.firstOrNull()?.let {
            preferences.saveLastTrackId(it.id)
            lastSavedTrackId = it.id
            recordTrackPlayed(it.id)
        }
        _playerState.update { it.copy(queue = tracks, currentTrack = tracks.firstOrNull()) }
        publishPlayerState()
    }

    fun replacePlaylistTracks(
        playlistId: String,
        tracks: List<Track>,
    ) {
        viewModelScope.launch {
            libraryScanner.replacePlaylistTracks(playlistId, tracks)
            val visibleTracks = _library.value.tracks
            _library.update { state ->
                state.copy(playlists = libraryScanner.buildPlaylists(visibleTracks))
            }
        }
    }

    fun importPlaylist(uri: Uri) {
        Log.d("Import", "Importing playlist from $uri")
        viewModelScope.launch {
            val result =
                runCatching {
                    val imported =
                        withContext(Dispatchers.IO) {
                            val app = getApplication<Application>()
                            val text =
                                app.contentResolver
                                    .openInputStream(uri)
                                    ?.use { input ->
                                        input.bufferedReader().use { it.readText() }
                                    }.orEmpty()
                            parseImportedPlaylists(uri, text, _library.value.allTracks.ifEmpty { _library.value.tracks })
                        }
                    Log.d("Import", "Parsed: $imported")
                    if (imported.isEmpty()) {
                        Log.d("Import", "Imported is empty, exit")
                        false
                    } else {
                        imported.forEach { playlist ->
                            if (playlist.tracks.isNotEmpty()) {
                                libraryScanner.createPlaylist(playlist.name, playlist.tracks)
                                Log.d("Import", "Playlist created ${playlist.name} and added ${playlist.tracks.size} tracks")
                            }
                        }
                        val visibleTracks = _library.value.tracks
                        _library.update { state ->
                            state.copy(playlists = libraryScanner.buildPlaylists(visibleTracks))
                        }
                        true
                    }
                }.getOrDefault(false)
            _importResult.emit(result)
        }
    }

    fun exportPlaylistsJson(): String = exportCustomPlaylists(_library.value.playlists.filter { it.id.startsWith("custom-") })

    private var lastQueueSource: List<Track>? = null
    private var lastHydratedQueue: List<Track> = emptyList()
    private var lastLibraryQueueSource: List<Track>? = null
    private var lastLibraryQueue: List<Track> = emptyList()

    private fun stableLibraryQueue(tracks: List<Track>): List<Track> {
        if (tracks === lastLibraryQueueSource) return lastLibraryQueue
        val built = controllerQueueFromLibrary(tracks)
        lastLibraryQueueSource = tracks
        lastLibraryQueue = built
        return built
    }

    private fun cachedHydrated(queue: List<Track>): List<Track> {
        if (queue === lastQueueSource) return lastHydratedQueue
        val hydrated = queue.map { it.withCachedYtmMetadata() }
        lastQueueSource = queue
        lastHydratedQueue = hydrated
        return hydrated
    }

    private fun publishPlayerState() {
        val player = controller ?: return
        val queue =
            _playerState.value.queue
                .takeIf { it.isNotEmpty() }
                ?: stableLibraryQueue(_library.value.tracks)
        val hydratedQueue = cachedHydrated(queue)
        val currentTrack =
            hydratedQueue.getOrNull(player.currentMediaItemIndex)
                ?: player.currentMediaItem
                    ?.mediaId
                    ?.toLongOrNull()
                    ?.let { mediaId -> _library.value.tracks.firstOrNull { it.id == mediaId } }
        if (currentTrack != null && currentTrack.id != lastSavedTrackId) {
            preferences.saveLastTrackId(currentTrack.id)
            if (hydratedQueue.isNotEmpty()) saveLastQueue(hydratedQueue)
            lastSavedTrackId = currentTrack.id
        }
        _playerState.update {
            it.copy(
                currentTrack = currentTrack,
                isPlaying = player.isPlaying,
                isBuffering = player.playbackState == Player.STATE_BUFFERING,
                durationMs = player.duration.takeIf { duration -> duration > 0 } ?: currentTrack?.durationMs ?: 0L,
                positionMs = player.currentPosition.coerceAtLeast(0L),
                bufferedPositionMs = player.bufferedPosition.coerceAtLeast(0L),
                shuffle = player.shuffleModeEnabled,
                repeatMode = player.repeatMode,
                queue = hydratedQueue,
                lyrics = if (currentTrack?.id == it.currentTrack?.id) it.lyrics else null,
                lyricsLoading = if (currentTrack?.id == it.currentTrack?.id) it.lyricsLoading else false,
            )
        }
        if (currentTrack != null) {
            loadLyrics(currentTrack)
        } else {
            loadedLyricsTrackId = null
            loadingLyricsTrackId = null
        }
    }

    private fun loadLyrics(track: Track) {
        if (loadedLyricsTrackId == track.id || loadingLyricsTrackId == track.id) return
        loadingLyricsTrackId = track.id
        _playerState.update { it.copy(lyrics = null, lyricsLoading = true) }
        viewModelScope.launch {
            val lyrics = lyricsRepository.lyricsFor(track)
            if (_playerState.value.currentTrack?.id == track.id) {
                loadedLyricsTrackId = track.id
                _playerState.update { it.copy(lyrics = lyrics, lyricsLoading = false) }
            }
            if (loadingLyricsTrackId == track.id) {
                loadingLyricsTrackId = null
            }
        }
    }

    private fun restoreOrSyncPlayerQueue(tracks: List<Track>) {
        val player = controller ?: return
        if (tracks.isEmpty()) return
        if (player.mediaItemCount > 0) {
            val queue = controllerQueueFromLibrary(tracks)
            if (queue.isNotEmpty()) {
                restoredTrack = true
                _playerState.update { it.copy(queue = queue) }
            }
            publishPlayerState()
            return
        }
        if (restoredTrack) return
        val trackId = preferences.loadLastTrackId()
        val queue = restoredQueueFromPreferences(tracks).ifEmpty { tracks }
        val startIndex = queue.indexOfFirst { it.id == trackId }
        if (startIndex < 0) return

        restoredTrack = true
        lastSavedTrackId = trackId
        player.shuffleModeEnabled = preferences.loadShuffleEnabled()
        player.repeatMode = preferences.loadRepeatMode()
        player.setMediaItems(queue.map { it.toMediaItem() }, startIndex, 0L)
        player.prepare()
        _playerState.update { it.copy(queue = queue) }
        publishPlayerState()
    }

    private fun saveLastQueue(queue: List<Track>) {
        preferences.saveLastQueueIds(queue.map { it.id }.distinct())
    }

    private fun restoredQueueFromPreferences(tracks: List<Track>): List<Track> {
        val tracksById = tracks.associateBy { it.id }
        return preferences.loadLastQueueIds().mapNotNull(tracksById::get)
    }

    private fun controllerQueueFromLibrary(tracks: List<Track>): List<Track> {
        val player = controller ?: return emptyList()
        if (tracks.isEmpty() || player.mediaItemCount == 0) return emptyList()
        val tracksById = tracks.associateBy { it.id }
        return (0 until player.mediaItemCount)
            .mapNotNull { index ->
                player
                    .getMediaItemAt(index)
                    .mediaId
                    .toLongOrNull()
                    ?.let(tracksById::get)
            }
    }

    private fun Track.withCachedYtmMetadata(): Track = ytmMetadataByTrackId[id]?.let { metadata -> withYtmMetadata(metadata) } ?: this

    private fun Track.withYtmMetadata(metadata: YtmPlaybackMetadata): Track =
        copy(
            title = metadata.title?.takeIf(String::isNotBlank) ?: title,
            artist = metadata.artist?.takeIf(String::isNotBlank) ?: artist,
            durationMs = metadata.durationMs.takeIf { it > 0L } ?: durationMs,
            artworkUri = metadata.thumbnailUrl?.takeIf(String::isNotBlank)?.let(Uri::parse) ?: artworkUri,
        )

    override fun onCleared() {
        preferences.unregisterSettingsListener(settingsListener)
        AppEvents.ytmPlaybackMetadata -= ytmMetadataObserver
        AppEvents.rescanLibrary -= rescanLibraryObserver
        controller?.release()
        controller = null
        controllerFuture?.let(MediaController::releaseFuture)
        controllerFuture = null
        super.onCleared()
    }
}

private fun Track.toMediaItem(): MediaItem =
    MediaItem
        .Builder()
        .setUri(uri)
        .setMediaId(id.toString())
        .setMediaMetadata(
            MediaMetadata
                .Builder()
                .setTitle(title)
                .setArtist(artist)
                .setAlbumTitle(album)
                .setArtworkUri(albumArtUri)
                .build(),
        ).build()

private fun me.ayra.music.ytm.YtmSong.toLocalTrack(): Track {
    val videoId = videoId ?: id
    return Track(
        id = stableYtmTrackId(videoId),
        title = title,
        artist = artist,
        album = album,
        durationMs = durationMs,
        uri = Uri.parse("ytm://$videoId"),
        albumId = 0L,
        folder = "YouTube Music",
        artworkUri = thumbnailUrl?.let(Uri::parse),
    )
}

private fun stableYtmTrackId(videoId: String): Long {
    var hash = 1125899906842597L
    videoId.forEach { hash = 31 * hash + it.code }
    return hash and Long.MAX_VALUE
}

private fun Context.trackFromExternalUri(uri: Uri): Track {
    val displayName =
        if (uri.scheme == "content") {
            runCatching {
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
            }.getOrNull()
        } else {
            uri.lastPathSegment
        }
    val title = displayName?.substringBeforeLast('.')?.takeIf { it.isNotBlank() } ?: "External audio"
    return Track(
        id = stableExternalTrackId(uri.toString()),
        title = title,
        artist = "Unknown artist",
        album = "Unknown album",
        durationMs = 0L,
        uri = uri,
        albumId = 0L,
        folder = uri.path?.substringBeforeLast('/', missingDelimiterValue = "External") ?: "External",
    )
}

private fun stableExternalTrackId(value: String): Long {
    var hash = 1125899906842597L
    value.forEach { hash = 31 * hash + it.code }
    return hash and Long.MAX_VALUE
}

private data class ImportedPlaylist(
    val name: String,
    val tracks: List<Track>,
)

private fun parseImportedPlaylists(
    uri: Uri,
    text: String,
    libraryTracks: List<Track>,
): List<ImportedPlaylist> {
    if (text.isBlank()) return emptyList()
    val name =
        uri.lastPathSegment
            ?.substringAfterLast('/')
            ?.substringBeforeLast('.')
            ?.ifBlank { null } ?: "Imported playlist"

    if (text.startsWith("#EXTM3U")) {
        Log.d("Import", "EXTM3U detected")
        return listOf(ImportedPlaylist(name, resolvePlaylistEntries(text.readM3uEntries(), emptyMap(), libraryTracks)))
    }

    val root = JSONObject(text)
    Log.d("Import", "JSON is $root")
    return when {
        root.has("members") -> {
            Log.d("Import", "Samsung music playlist detected")
            parseSamsungPlaylist(text, name, libraryTracks)
        }

        root.has("playlists") -> {
            Log.d("Import", "Ayra music playlist detected")
            parseAmsPlaylists(text, name, libraryTracks)
        }

        else -> {
            Log.d("Import", "Not detected any supported playlist file")
            listOf()
        }
    }
}

private fun parseAmsPlaylists(
    text: String,
    fallbackName: String,
    libraryTracks: List<Track>,
): List<ImportedPlaylist> =
    runCatching {
        val root = JSONObject(text)
        val playlists = root.optJSONArray("playlists")
        if (playlists != null) {
            (0 until playlists.length()).mapNotNull { index ->
                playlists.optJSONObject(index)?.toImportedPlaylist(fallbackName, libraryTracks)
            }
        } else {
            listOfNotNull(root.toImportedPlaylist(fallbackName, libraryTracks))
        }
    }.getOrDefault(emptyList())

private fun JSONObject.toImportedPlaylist(
    fallbackName: String,
    libraryTracks: List<Track>,
): ImportedPlaylist? {
    val entries = optJSONArray("tracks") ?: return null
    val references =
        (0 until entries.length()).mapNotNull { index ->
            val item = entries.get(index)
            when (item) {
                is JSONObject -> item.optString("uri").ifBlank { item.optString("path") }.ifBlank { item.optString("title") }
                else -> item?.toString()
            }?.takeIf { it.isNotBlank() }
        }
    return ImportedPlaylist(
        name = optString("name").ifBlank { fallbackName },
        tracks = resolvePlaylistEntries(references, emptyMap(), libraryTracks),
    )
}

private fun parseSamsungPlaylist(
    text: String,
    fallbackName: String,
    libraryTracks: List<Track>,
): List<ImportedPlaylist> =
    runCatching {
        val root = JSONObject(text)

        val members =
            root.optJSONArray("members")
                ?: return emptyList()

        // Extract entries with title info for title-based matching
        val entriesWithTitles =
            (0 until members.length())
                .mapNotNull { index ->
                    members.optJSONObject(index)
                }.sortedBy {
                    it.optInt("order", Int.MAX_VALUE)
                }.mapNotNull { member ->
                    val path = member.optString("info").takeIf(String::isNotBlank)
                    val title = member.optString("title").takeIf(String::isNotBlank)
                    if (path != null) Pair(path, title) else null
                }

        val entries = entriesWithTitles.map { it.first }

        listOf(
            ImportedPlaylist(
                name = root.optString("name").ifBlank { fallbackName },
                tracks = resolvePlaylistEntries(entries, entriesWithTitles.associate { it.first to (it.second ?: "") }, libraryTracks),
            ),
        )
    }.getOrDefault(emptyList())

private fun String.readM3uEntries(): List<String> =
    lineSequence()
        .map { it.trim() }
        .filter { it.isNotBlank() && !it.startsWith("#") }
        .toList()

private fun resolvePlaylistEntries(
    entries: List<String>,
    titlesByPath: Map<String, String> = emptyMap(),
    libraryTracks: List<Track>,
): List<Track> {
    Log.d("Import", "libraryTracks size=${libraryTracks.size}")

    libraryTracks.reversed().take(10).forEach {
        Log.d("Import", "track=${it.title}")
        Log.d("Import", "path=${it.path}")
    }

    val byUri = libraryTracks.associateBy { it.uri.toString() }
    val byPath =
        libraryTracks.associateBy {
            it.path
                ?.replace('\\', '/')
                ?.lowercase(Locale.ROOT)
        }

    // Also index by URI path for content:// URIs
    val byUriPath =
        libraryTracks.associateBy {
            it.uri.path
                ?.replace('\\', '/')
                ?.lowercase(Locale.ROOT)
        }

    // Also index by title for title-based matching
    val byTitle =
        libraryTracks.associateBy {
            it.title.lowercase(Locale.ROOT)
        }

    return entries
        .mapNotNull { raw ->
            val normalized = normalizePlaylistPath(raw)
            Log.d("Import", "lookup=$normalized")

            byUri[raw]
                ?: byPath[normalized]
                ?: byUriPath[normalized]
                ?: titlesByPath[normalized]?.let { title -> byTitle[title.lowercase(Locale.ROOT)] }
                ?: byTitle[File(normalized).nameWithoutExtension]
        }.distinctBy { it.id }
}

private fun normalizePlaylistPath(path: String): String {
    var p = path.replace('\\', '/').lowercase(Locale.ROOT)

    while (p.startsWith("../")) {
        p = p.removePrefix("../")
    }

    p = p.removePrefix("./")

    p = p.removePrefix("file://")

    if (p.startsWith("content://")) {
        return p
    }

    if (p.startsWith("/storage/")) {
        return p
    }

    if (Regex("^[a-z0-9]{4}-[a-z0-9]{4}/").containsMatchIn(p)) {
        return "/storage/$p"
    }

    if (p.startsWith("music/")) {
        return "/storage/emulated/0/$p"
    }

    return "/storage/emulated/0/$p"
}

private fun exportCustomPlaylists(playlists: List<PlaylistGroup>): String {
    val root = JSONObject()
    val array = JSONArray()
    playlists.forEach { playlist ->
        val playlistJson = JSONObject()
        playlistJson.put("name", playlist.title)
        val tracksJson = JSONArray()
        playlist.tracks.forEach { track ->
            tracksJson.put(
                JSONObject()
                    .put("uri", track.uri.toString())
                    .put("title", track.title)
                    .put("artist", track.artist)
                    .put("album", track.album),
            )
        }
        playlistJson.put("tracks", tracksJson)
        array.put(playlistJson)
    }
    root.put("format", "ams")
    root.put("version", 1)
    root.put("playlists", array)
    return root.toString(2)
}

data class CachedLibrary(
    val tracks: List<Track>,
    val favorites: Set<Long>,
    val favoriteItems: List<FavoriteItem>,
    val trackStats: Map<Long, TrackStats>,
    val snapshot: List<TrackSnapshot> = emptyList(),
)

private fun CachedLibrary.mergeWithActiveLibrary(
    activeTracks: List<Track>,
    activeSnapshot: List<TrackSnapshot>,
): CachedLibrary {
    if (activeTracks.isEmpty() || activeSnapshot.isEmpty() || activeTracks.size != activeSnapshot.size) {
        return this
    }

    val merged = LinkedHashMap<String, Pair<TrackSnapshot, Track>>()
    activeSnapshot.zip(activeTracks).forEach { (snapshot, track) ->
        merged[snapshot.cacheKey] = snapshot to track
    }
    snapshot.zip(tracks).forEach { (snapshot, track) ->
        merged[snapshot.cacheKey] = snapshot to track
    }

    val sorted =
        merged
            .values
            .sortedBy { (_, track) -> track.title.lowercase(Locale.getDefault()) }
    return copy(
        tracks = sorted.map { it.second },
        snapshot = sorted.map { it.first },
    )
}

private suspend fun LibraryDao.loadLibraryFavorites(): List<FavoriteItem> {
    val itemFavorites = loadFavoriteItems().map { FavoriteItem(it.type, it.key, it.addedAt) }
    val itemTrackIds =
        itemFavorites
            .filter { it.type == FavoriteType.Track }
            .mapNotNull { it.key.toLongOrNull() }
            .toSet()
    val legacyTrackFavorites =
        loadFavoriteIds()
            .filterNot { it in itemTrackIds }
            .map { FavoriteItem(FavoriteType.Track, it.toString(), 0L) }
    return (itemFavorites + legacyTrackFavorites).sortedByDescending { it.addedAt }
}

private fun List<FavoriteItem>.trackIds(): Set<Long> =
    filter { it.type == FavoriteType.Track }
        .mapNotNull { it.key.toLongOrNull() }
        .toSet()

private fun List<TrackStatsEntity>.toTrackStatsMap(): Map<Long, TrackStats> =
    associate { entity ->
        entity.trackId to
            TrackStats(
                trackId = entity.trackId,
                playCount = entity.playCount,
                lastPlayed = entity.lastPlayed,
                skipCount = entity.skipCount,
            )
    }

class LibraryScanner(
    context: Context,
) {
    private val appContext = context.applicationContext
    private val dao = LibraryDatabase.get(context).libraryDao()
    private val mediaStoreScanner = MediaStoreScanner(context)
    private val vgmFileScanner = VgmFileScanner(context)
    private var customPlaylistsCache: List<PlaylistGroup> = emptyList()

    suspend fun loadCachedLibrary(): CachedLibrary =
        withContext(Dispatchers.IO) {
            val cachedTracks = dao.loadTracks()
            val audioInfo = dao.loadAudioInfo(cachedTracks.map { it.trackId }).associate { it.trackId to it.toAudioInfo() }
            val favoriteItems = dao.loadLibraryFavorites()
            val trackStats = dao.loadTrackStats().toTrackStatsMap()
            val tracks = cachedTracks.map { it.toTrack(audioInfo[it.trackId]) }
            customPlaylistsCache = dao.loadCustomPlaylists(tracks)
            CachedLibrary(
                tracks = tracks,
                favorites = favoriteItems.trackIds(),
                favoriteItems = favoriteItems,
                trackStats = trackStats,
                snapshot = cachedTracks.map { it.toSnapshot() },
            )
        }

    suspend fun refreshLibrary(onPartial: suspend (CachedLibrary) -> Unit = {}): CachedLibrary =
        withContext(Dispatchers.IO) {
            val favoriteItems = dao.loadLibraryFavorites()
            val favorites = favoriteItems.trackIds()
            val trackStats = dao.loadTrackStats().toTrackStatsMap()
            val audioTracks =
                mediaStoreScanner.loadTracks(dao) { partialTracks ->
                    val sortedPartial = partialTracks.sortedForLibrary()
                    onPartial(
                        CachedLibrary(
                            tracks = sortedPartial.map { it.track },
                            favorites = favorites,
                            favoriteItems = favoriteItems,
                            trackStats = trackStats,
                            snapshot = sortedPartial.map { it.toSnapshot() },
                        ),
                    )
                }
            val vgmTracks =
                if (BuildConfig.IS_VGM_BUILD) {
                    vgmFileScanner.loadTracks(dao) { partialTracks ->
                        val sortedPartial =
                            (audioTracks + partialTracks)
                                .distinctBy { it.track.uri }
                                .sortedForLibrary()
                        onPartial(
                            CachedLibrary(
                                tracks = sortedPartial.map { it.track },
                                favorites = favorites,
                                favoriteItems = favoriteItems,
                                trackStats = trackStats,
                                snapshot = sortedPartial.map { it.toSnapshot() },
                            ),
                        )
                    }
                } else {
                    emptyList()
                }

            dao.replaceSourceTracks(LibrarySource.MediaStore, audioTracks.map { it.toEntity() })
            if (BuildConfig.IS_VGM_BUILD) {
                val vgmEntities = vgmTracks.map { it.toEntity() }
                dao.replaceSourceTracks(LibrarySource.Vgm, vgmEntities)
                dao.replaceVgmMetadata(vgmEntities.map { it.toVgmMetadata() })
            } else {
                dao.replaceSourceTracks(LibrarySource.Vgm, emptyList())
            }
            val extractedAudioInfo = (audioTracks + vgmTracks).mapNotNull { it.audioInfo }.map { it.toEntity() }
            if (extractedAudioInfo.isNotEmpty()) {
                dao.upsertAudioInfo(extractedAudioInfo)
            }

            val cachedTracks = dao.loadTracks()
            if (cachedTracks.isNotEmpty()) {
                dao.deleteMissingAudioInfo(cachedTracks.map { it.trackId })
            }
            val audioInfo = dao.loadAudioInfo(cachedTracks.map { it.trackId }).associate { it.trackId to it.toAudioInfo() }
            dao.replaceDerivedCaches(cachedTracks)
            val tracks = cachedTracks.map { it.toTrack(audioInfo[it.trackId]) }
            customPlaylistsCache = dao.loadCustomPlaylists(tracks)
            CachedLibrary(
                tracks = tracks,
                favorites = favorites,
                favoriteItems = favoriteItems,
                trackStats = dao.loadTrackStats().toTrackStatsMap(),
                snapshot = cachedTracks.map { it.toSnapshot() },
            )
        }

    suspend fun setFavorite(
        trackId: Long,
        favorite: Boolean,
    ) = withContext(Dispatchers.IO) {
        setFavoriteItem(FavoriteType.Track, trackId.toString(), favorite)
    }

    suspend fun setFavoriteItem(
        type: String,
        key: String,
        favorite: Boolean,
    ) = withContext(Dispatchers.IO) {
        if (favorite) {
            dao.upsertFavoriteItem(FavoriteItemEntity(type, key, System.currentTimeMillis()))
            if (type == FavoriteType.Track) {
                key.toLongOrNull()?.let { dao.upsertFavorite(FavoriteEntity(it)) }
            }
        } else {
            dao.deleteFavoriteItem(type, key)
            if (type == FavoriteType.Track) {
                key.toLongOrNull()?.let { dao.deleteFavorite(it) }
            }
        }
    }

    suspend fun recordTrackPlayed(
        trackId: Long,
        playedAt: Long,
    ) = withContext(Dispatchers.IO) {
        val current = dao.loadTrackStats(trackId)
        dao.upsertTrackStats(
            TrackStatsEntity(
                trackId = trackId,
                playCount = (current?.playCount ?: 0) + 1,
                lastPlayed = playedAt,
                skipCount = current?.skipCount ?: 0,
            ),
        )
    }

    suspend fun recordTrackSkipped(trackId: Long) =
        withContext(Dispatchers.IO) {
            val current = dao.loadTrackStats(trackId)
            dao.upsertTrackStats(
                TrackStatsEntity(
                    trackId = trackId,
                    playCount = current?.playCount ?: 0,
                    lastPlayed = current?.lastPlayed ?: 0L,
                    skipCount = (current?.skipCount ?: 0) + 1,
                ),
            )
        }

    suspend fun createPlaylist(
        name: String,
        tracks: List<Track>,
    ) = withContext(Dispatchers.IO) {
        val now = System.currentTimeMillis()
        val id = "custom-$now"
        dao.upsertCustomPlaylist(CustomPlaylistEntity(id, name, now))
        dao.replaceCustomPlaylistTracks(
            id,
            tracks.distinctBy { it.id }.mapIndexed { index, track ->
                CustomPlaylistTrackEntity(id, track.id, index, now)
            },
        )
        customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
    }

    suspend fun addTracksToPlaylist(
        playlistId: String,
        tracks: List<Track>,
    ) = withContext(Dispatchers.IO) {
        val existing = dao.loadCustomPlaylistTracks().filter { it.playlistId == playlistId }
        val existingIds = existing.map { it.trackId }.toSet()
        val now = System.currentTimeMillis()
        val additions =
            tracks
                .distinctBy { it.id }
                .filterNot { it.id in existingIds }
                .mapIndexed { index, track ->
                    CustomPlaylistTrackEntity(playlistId, track.id, existing.size + index, now)
                }
        if (additions.isNotEmpty()) {
            dao.upsertCustomPlaylistTracks(additions)
            customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
        }
    }

    suspend fun renamePlaylist(
        playlistId: String,
        name: String,
    ) = withContext(Dispatchers.IO) {
        if (!playlistId.startsWith("custom-")) return@withContext
        dao.renameCustomPlaylist(playlistId, name)
        customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
    }

    suspend fun deletePlaylists(playlistIds: List<String>) =
        withContext(Dispatchers.IO) {
            playlistIds
                .filter { it.startsWith("custom-") }
                .distinct()
                .forEach { playlistId ->
                    dao.deleteCustomPlaylistTracks(playlistId)
                    dao.deleteCustomPlaylist(playlistId)
                    dao.deleteFavoriteItem(FavoriteType.Playlist, playlistId)
                }
            customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
        }

    suspend fun deleteTracksPermanently(tracks: List<Track>) =
        withContext(Dispatchers.IO) {
            val uniqueTracks = tracks.distinctBy { it.id }
            uniqueTracks.forEach { track ->
                runCatching {
                    when (track.uri.scheme) {
                        "file" -> {
                            track.uri.path?.let { File(it).delete() }
                        }

                        else -> {
                            dao
                                .loadTracks()
                                .firstOrNull { it.trackId == track.id }
                                ?.source
                                ?.takeIf { it == LibrarySource.Vgm }
                                ?.let { track.uri.path?.let { path -> File(path).delete() } }
                                ?: appContext.contentResolver.delete(track.uri, null, null)
                        }
                    }
                }
            }
            val ids = uniqueTracks.map { it.id }
            if (ids.isNotEmpty()) {
                dao.deleteTracksByIds(ids)
                dao.deleteAudioInfoByTrackIds(ids)
                ids.forEach {
                    dao.deleteFavorite(it)
                    dao.deleteFavoriteItem(FavoriteType.Track, it.toString())
                }
            }
            customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
        }

    suspend fun replacePlaylistTracks(
        playlistId: String,
        tracks: List<Track>,
    ) = withContext(Dispatchers.IO) {
        val now = System.currentTimeMillis()
        dao.replaceCustomPlaylistTracks(
            playlistId,
            tracks.distinctBy { it.id }.mapIndexed { index, track ->
                CustomPlaylistTrackEntity(playlistId, track.id, index, now)
            },
        )
        customPlaylistsCache = dao.loadCustomPlaylists(dao.loadTracks().map { it.toTrack() })
    }

    fun buildPlaylists(tracks: List<Track>): List<PlaylistGroup> =
        customPlaylistsCache +
            listOf(
                PlaylistGroup("recently-added", "Recently added", tracks.take(50), tracks.firstOrNull()?.albumArtUri),
                PlaylistGroup("most-played", "Most played", tracks.sortedBy { it.title }.take(50), tracks.getOrNull(1)?.albumArtUri),
            )
}

private suspend fun LibraryDao.loadCustomPlaylists(tracks: List<Track>): List<PlaylistGroup> {
    val tracksById = tracks.associateBy { it.id }
    val playlistTracks = loadCustomPlaylistTracks().groupBy { it.playlistId }
    return loadCustomPlaylists().map { playlist ->
        val items =
            playlistTracks[playlist.playlistId]
                .orEmpty()
                .sortedBy { it.position }
                .mapNotNull { tracksById[it.trackId] }
        PlaylistGroup(
            id = playlist.playlistId,
            title = playlist.name,
            tracks = items,
            artwork = items.firstOrNull()?.albumArtUri,
            createdAt = playlist.createdAt,
        )
    }
}

class MediaStoreScanner(
    private val context: Context,
) {
    suspend fun loadTracks(
        dao: LibraryDao,
        onPartial: suspend (List<ScannedTrack>) -> Unit = {},
    ): List<ScannedTrack> {
        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection =
            buildList {
                add(MediaStore.Audio.Media._ID)
                add(MediaStore.Audio.Media.TITLE)
                add(MediaStore.Audio.Media.ARTIST)
                add(MediaStore.Audio.Media.ALBUM)
                add(MediaStore.Audio.Media.DURATION)
                add(MediaStore.Audio.Media.ALBUM_ID)
                add(MediaStore.Audio.Media.TRACK)
                add(MediaStore.Audio.Media.YEAR)
                add(MediaStore.Audio.Media.DISPLAY_NAME)
                add(MediaStore.Audio.Media.DATE_ADDED)
                add(MediaStore.Audio.Media.DATE_MODIFIED)
                add(MediaStore.Audio.Media.SIZE)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) add(MediaStore.Audio.Media.RELATIVE_PATH)
                @Suppress("DEPRECATION")
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) add(MediaStore.Audio.Media.DATA)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) add(MediaStore.MediaColumns.VOLUME_NAME)
            }.toTypedArray()

        val scanned = mutableListOf<ScannedTrack>()
        context.contentResolver
            .query(
                collection,
                projection,
                "${MediaStore.Audio.Media.IS_MUSIC} != 0",
                null,
                "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC",
            )?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                val albumIdColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
                val trackNumberColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
                val yearColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
                val dateAddedColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
                val dateModifiedColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
                val sizeColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
                val displayNameColumn =
                    cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
                val relativePathColumn =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                    } else {
                        @Suppress("DEPRECATION")
                        cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
                    }

                val batch = mutableListOf<ScannedTrack>()

                while (cursor.moveToNext()) {
                    val relative =
                        cursor.getStringOrNull(relativePathColumn).orEmpty()

                    val displayName =
                        cursor.getStringOrNull(displayNameColumn).orEmpty()

                    val fullPath = cursor.resolvePath(relative, displayName)

                    val id = cursor.getLong(idColumn)
                    val uri = ContentUris.withAppendedId(collection, id)
                    val title = cursor.getString(titleColumn)?.takeIf { it.isNotBlank() } ?: "Unknown title"
                    val artist = cursor.getString(artistColumn)?.takeIf { it.isNotBlank() } ?: "Unknown artist"
                    val album = cursor.getString(albumColumn)?.takeIf { it.isNotBlank() } ?: "Unknown album"
                    val folder =
                        relative
                            .trimEnd('/')
                            .ifBlank { "Music" }
                    val trackMetadata = cursor.getInt(trackNumberColumn).toTrackMetadata()
                    val track =
                        Track(
                            id = id,
                            title = title,
                            artist = artist,
                            album = album,
                            durationMs = cursor.getLong(durationColumn).coerceAtLeast(0L),
                            uri = uri,
                            albumId = cursor.getLong(albumIdColumn),
                            folder = folder,
                            trackNumber = trackMetadata.trackNumber,
                            discNumber = trackMetadata.discNumber,
                            year = cursor.getInt(yearColumn).takeIf { it > 0 } ?: 0,
                            dateAddedMs = cursor.getLong(dateAddedColumn).coerceAtLeast(0L) * 1_000L,
                            path = fullPath,
                        )

                    val rawTrack =
                        ScannedTrack(
                            track = track,
                            cacheKey = fullPath ?: uri.toString(),
                            source = LibrarySource.MediaStore,
                            lastModifiedMs = cursor.getLong(dateModifiedColumn).coerceAtLeast(0L) * 1_000L,
                            sizeBytes = cursor.getLong(sizeColumn).coerceAtLeast(0L),
                        )

                    batch += rawTrack

                    if (batch.size >= 100) {
                        val resolved = batch.reuseUnchangedCache(dao)
                        scanned += resolved
                        onPartial(scanned.toList())
                        batch.clear()
                    }
                }

                if (batch.isNotEmpty()) {
                    val resolved = batch.reuseUnchangedCache(dao)
                    scanned += resolved
                    onPartial(scanned.toList())
                }
            }
        return scanned
    }

    private suspend fun List<ScannedTrack>.reuseUnchangedCache(dao: LibraryDao): List<ScannedTrack> {
        if (isEmpty()) return emptyList()
        val cached = dao.loadTracksByCacheKey(map { it.cacheKey }).associateBy { it.cacheKey }
        val cachedAudioInfo = dao.loadAudioInfo(cached.values.map { it.trackId }).associate { it.trackId to it.toAudioInfo() }
        return map { scanned ->
            val cachedTrack = cached[scanned.cacheKey]
            if (
                cachedTrack != null &&
                cachedTrack.lastModifiedMs == scanned.lastModifiedMs &&
                cachedTrack.sizeBytes == scanned.sizeBytes &&
                cachedTrack.trackNumber == scanned.track.trackNumber &&
                cachedTrack.discNumber == scanned.track.discNumber &&
                cachedTrack.dateAddedMs == scanned.track.dateAddedMs
            ) {
                val audioInfo = cachedAudioInfo[cachedTrack.trackId]
                val copied = scanned.track.copy(audioInfo = audioInfo)
                println("before=${scanned.track.path}")
                println("after=${copied.path}")
                scanned.copy(track = copied, audioInfo = audioInfo)
            } else {
                val audioInfo = context.extractAudioInfo(scanned.track, scanned.source)
                val copied = scanned.track.copy(audioInfo = audioInfo)
                scanned.copy(track = copied, audioInfo = audioInfo)
            }
        }
    }

    private fun Cursor.resolvePath(
        relative: String,
        displayName: String,
    ): String? {
        val dataIndex = getColumnIndex(MediaStore.Audio.Media.DATA)

        if (dataIndex >= 0) {
            getString(dataIndex)
                ?.takeIf { it.isNotBlank() }
                ?.let {
                    Log.d("SCAN", "DATA=$it")
                    return it.normalizePath()
                }
        }

        if (Build.VERSION.SDK_INT >= 29) {
            val volume =
                getString(
                    getColumnIndexOrThrow(MediaStore.MediaColumns.VOLUME_NAME),
                )

            Log.d("SCAN", "VOLUME=$volume")

            val root =
                if (volume == MediaStore.VOLUME_EXTERNAL_PRIMARY) {
                    "/storage/emulated/0"
                } else {
                    "/storage/$volume"
                }

            Log.d(
                "SCAN",
                "volume=$root relative=$relative full=${"$root/${relative.trimEnd('/')}/$displayName"}",
            )
            return "$root/${relative.trimEnd('/')}/$displayName"
                .normalizePath()
        }

        return null
    }

    private fun String.normalizePath() =
        replace('\\', '/')
            .replace(Regex("/+"), "/")
            .lowercase(Locale.ROOT)
}

private fun List<Track>.filterVisible(hiddenFolders: Set<String>): List<Track> {
    if (hiddenFolders.isEmpty()) return this
    return filterNot { track -> track.folder in hiddenFolders }
}

private fun Context.extractAudioInfo(
    track: Track,
    source: String,
): AudioInfo? {
    if (source == LibrarySource.Vgm) {
        return extractVgmAudioInfo(track) ?: track.basicFileAudioInfo()
    }
    return extractMediaAudioInfo(track)
}

private fun Context.extractMediaAudioInfo(track: Track): AudioInfo? =
    runCatching {
        val extractor = MediaExtractor()
        try {
            contentResolver.openAssetFileDescriptor(track.uri, "r")?.use { descriptor ->
                if (descriptor.length >= 0) {
                    extractor.setDataSource(descriptor.fileDescriptor, descriptor.startOffset, descriptor.length)
                } else {
                    extractor.setDataSource(descriptor.fileDescriptor)
                }
            } ?: return@runCatching null
            val format =
                (0 until extractor.trackCount)
                    .asSequence()
                    .map { extractor.getTrackFormat(it) }
                    .firstOrNull { it.getStringOrNull(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
                    ?: return@runCatching null
            AudioInfo(
                trackId = track.id,
                codec = format.getStringOrNull(MediaFormat.KEY_MIME)?.toAudioCodecLabel(track.uri),
                sampleRate = format.getIntOrNull(MediaFormat.KEY_SAMPLE_RATE),
                bitDepth = format.getIntOrNull("bits-per-sample") ?: format.getIntOrNull("pcm-encoding").pcmEncodingBitDepth(),
                bitrate = format.getIntOrNull(MediaFormat.KEY_BIT_RATE),
                channels = format.getIntOrNull(MediaFormat.KEY_CHANNEL_COUNT),
            )
        } finally {
            extractor.release()
        }
    }.getOrNull()

private fun extractVgmAudioInfo(track: Track): AudioInfo? {
    val path = track.uri.path ?: return null
    return runCatching {
        val loopModeClass = Class.forName("me.ayra.vgmstream.LoopMode")
        val normalLoopMode = loopModeClass.enumConstants.orEmpty().first { (it as Enum<*>).name == "Normal" }
        val factoryClass = Class.forName("me.ayra.vgmstream.VgmDecoderFactory")
        val factory = factoryClass.getField("INSTANCE").get(null)
        val decoder =
            factoryClass
                .getMethod("open", String::class.java, Double::class.javaPrimitiveType, Long::class.javaPrimitiveType, loopModeClass)
                .invoke(factory, path, 1.0, 0L, normalLoopMode)
        try {
            AudioInfo(
                trackId = track.id,
                codec = track.fileCodecLabel(defaultLabel = "VGM"),
                sampleRate = decoder.javaClass.getMethod("getSampleRate").invoke(decoder) as? Int,
                bitDepth = 16,
                bitrate = estimateBitrate(track),
                channels = decoder.javaClass.getMethod("getChannels").invoke(decoder) as? Int,
            )
        } finally {
            runCatching { decoder.javaClass.getMethod("close").invoke(decoder) }
        }
    }.getOrNull()
}

private fun Track.basicFileAudioInfo(): AudioInfo =
    AudioInfo(
        trackId = id,
        codec = fileCodecLabel(defaultLabel = "VGM"),
        sampleRate = null,
        bitDepth = null,
        bitrate = estimateBitrate(this),
        channels = null,
    )

private fun Track.fileCodecLabel(defaultLabel: String): String =
    uri.lastPathSegment
        ?.substringAfterLast('.', missingDelimiterValue = "")
        ?.uppercase(Locale.ROOT)
        ?.ifBlank { null }
        ?: defaultLabel

private fun MediaFormat.getStringOrNull(key: String): String? = runCatching { if (containsKey(key)) getString(key) else null }.getOrNull()

private fun MediaFormat.getIntOrNull(key: String): Int? =
    runCatching { if (containsKey(key)) getInteger(key) else null }.getOrNull()?.takeIf { it > 0 }

private fun Int?.pcmEncodingBitDepth(): Int? =
    when (this) {
        2 -> 16
        3 -> 8
        4 -> 32
        21 -> 24
        22 -> 32
        else -> null
    }

private fun String.toAudioCodecLabel(uri: Uri): String {
    val mime = substringAfter("audio/", this).substringBefore(';').lowercase(Locale.ROOT)
    val label =
        when {
            mime.contains("flac") -> "FLAC"
            mime.contains("mpeg") || mime == "mp3" -> "MP3"
            mime.contains("mp4a") || mime.contains("aac") -> "AAC"
            mime.contains("opus") -> "OPUS"
            mime.contains("vorbis") || mime.contains("ogg") -> "OGG"
            mime.contains("wav") || mime.contains("raw") -> "PCM"
            else -> null
        }
    return label
        ?: uri.lastPathSegment
            ?.substringAfterLast('.', missingDelimiterValue = "")
            ?.uppercase(Locale.ROOT)
            ?.ifBlank { null }
        ?: mime.uppercase(Locale.ROOT)
}

private fun estimateBitrate(track: Track): Int? {
    val durationMs = track.durationMs.takeIf { it > 0 } ?: return null
    val path = track.uri.path ?: return null
    val sizeBytes = File(path).takeIf { it.exists() }?.length()?.takeIf { it > 0 } ?: return null
    return ((sizeBytes * 8_000L) / durationMs).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
}

private data class TrackMetadata(
    val discNumber: Int,
    val trackNumber: Int,
)

private fun Int.toTrackMetadata(): TrackMetadata {
    val normalized = this % 1_000
    val disc = (this / 1_000).takeIf { it > 0 } ?: 0
    val track = normalized.takeIf { it > 0 } ?: takeIf { it > 0 } ?: 0
    return TrackMetadata(discNumber = disc, trackNumber = track)
}

private fun List<ScannedTrack>.sortedForLibrary(): List<ScannedTrack> = sortedBy { it.track.title.lowercase(Locale.getDefault()) }

class VgmFileScanner(
    private val context: Context,
) {
    suspend fun loadTracks(
        dao: LibraryDao,
        onPartial: suspend (List<ScannedTrack>) -> Unit = {},
    ): List<ScannedTrack> {
        val scanned = mutableListOf<ScannedTrack>()
        scanRoots().forEach { root ->
            root.walkReadableFiles { file ->
                if (!file.isVgmFile()) return@walkReadableFiles
                try {
                    scanned += file.toScannedTrack(dao)
                    onPartial(
                        scanned
                            .distinctBy { it.track.uri }
                            .sortedWith(compareBy({ it.track.folder.lowercase(Locale.ROOT) }, { it.track.title.lowercase(Locale.ROOT) })),
                    )
                } catch (e: Exception) {
                    Log.e("VgmFileScanner", "Failed to scan ${file.absolutePath}", e)
                }
            }
        }
        return scanned
            .distinctBy { it.track.uri }
            .sortedWith(compareBy({ it.track.folder.lowercase(Locale.ROOT) }, { it.track.title.lowercase(Locale.ROOT) }))
    }

    private suspend fun File.toScannedTrack(dao: LibraryDao): ScannedTrack {
        val cached = dao.loadVgmMetadata(listOf(absolutePath)).associateBy { it.path }
        val cachedTrack = dao.loadTracksByCacheKey(listOf(absolutePath)).associateBy { it.cacheKey }
        val cachedAudioInfo =
            if (cachedTrack.isEmpty()) {
                emptyMap()
            } else {
                dao.loadAudioInfo(cachedTrack.values.map { it.trackId }).associate { it.trackId to it.toAudioInfo() }
            }
        return toScannedTrack(cached, cachedAudioInfo)
    }

    private fun File.toScannedTrack(
        cached: Map<String, me.ayra.music.data.VgmMetadataEntity>,
        cachedAudioInfo: Map<Long, AudioInfo> = emptyMap(),
    ): ScannedTrack {
        val lastModifiedMs = lastModified().coerceAtLeast(0L)
        val sizeBytes = length().coerceAtLeast(0L)
        val cachedMetadata = cached[absolutePath]
        val trackId = stableVgmTrackId(absolutePath)
        val track =
            if (
                cachedMetadata != null &&
                cachedMetadata.lastModifiedMs == lastModifiedMs &&
                cachedMetadata.sizeBytes == sizeBytes
            ) {
                val audioInfo = cachedAudioInfo[trackId]
                Track(
                    id = trackId,
                    title = cachedMetadata.title,
                    artist = cachedMetadata.artist,
                    album = cachedMetadata.album,
                    durationMs = cachedMetadata.durationMs,
                    uri = Uri.fromFile(this),
                    albumId = 0L,
                    folder = cachedMetadata.folder,
                    dateAddedMs = lastModifiedMs,
                    audioInfo = audioInfo,
                )
            } else {
                toVgmTrack()
            }
        val audioInfo = track.audioInfo ?: context.extractAudioInfo(track, LibrarySource.Vgm)
        return ScannedTrack(
            track = track.copy(audioInfo = audioInfo),
            cacheKey = absolutePath,
            source = LibrarySource.Vgm,
            lastModifiedMs = lastModifiedMs,
            sizeBytes = sizeBytes,
            audioInfo = audioInfo,
        )
    }

    private fun scanRoots(): List<File> {
        val roots = linkedSetOf<File>()
        @Suppress("DEPRECATION")
        Environment
            .getExternalStorageDirectory()
            ?.takeIf { it.exists() && it.isDirectory }
            ?.let(roots::add)
        @Suppress("DEPRECATION")
        context
            .getExternalMediaDirs()
            .filterNotNull()
            .mapNotNull { it.storageRootOrNull() }
            .forEach(roots::add)
        context
            .getExternalFilesDirs(null)
            .filterNotNull()
            .mapNotNull { it.storageRootOrNull() }
            .forEach(roots::add)
        return roots.filter { it.exists() && it.isDirectory && it.canRead() }
    }

    private fun File.storageRootOrNull(): File? {
        val segments = absoluteFile.absolutePath.split(File.separator)
        val androidIndex = segments.indexOf("Android")
        if (androidIndex <= 0) return this.takeIf { it.exists() && it.isDirectory }
        return File(segments.take(androidIndex).joinToString(File.separator))
            .takeIf { it.exists() && it.isDirectory }
    }

    private suspend fun File.walkReadableFiles(onFile: suspend (File) -> Unit) {
        val pending = ArrayDeque<File>()
        pending += this
        while (pending.isNotEmpty()) {
            val current = pending.removeLast()
            if (!current.canRead() || current.shouldSkipScan()) continue
            if (current.isFile) {
                onFile(current)
                continue
            }
            val children =
                runCatching { current.listFiles() }.getOrElse { e ->
                    Log.e("VgmFileScanner", "Failed to list files in ${current.absolutePath}", e)
                    null
                } ?: continue
            children.forEach { child -> pending += child }
        }
    }

    private fun File.shouldSkipScan(): Boolean {
        if (name.startsWith(".")) return true
        val normalized = absolutePath.replace('\\', '/')
        return normalized.contains("/Android/data/") || normalized.contains("/Android/obb/")
    }

    private fun File.isVgmFile(): Boolean = isFile && extension.lowercase(Locale.ROOT) in VGM_EXTENSIONS

    private fun File.toVgmTrack(): Track {
        val folderPath = parentFile?.absolutePath?.toDisplayFolder() ?: "VGM"
        return Track(
            id = stableVgmTrackId(absolutePath),
            title = name.substringBeforeLast('.', name),
            artist = "VGM",
            album = folderPath.substringAfterLast('/').ifBlank { "VGM" },
            durationMs = 0L,
            uri = Uri.fromFile(this),
            albumId = 0L,
            folder = folderPath,
            dateAddedMs = lastModified().coerceAtLeast(0L),
        )
    }

    private fun String.toDisplayFolder(): String {
        @Suppress("DEPRECATION")
        val storageRoot = Environment.getExternalStorageDirectory()?.absolutePath?.replace('\\', '/')
        val normalized = replace('\\', '/').trimEnd('/')
        return storageRoot
            ?.takeIf { normalized.startsWith(it) }
            ?.let { normalized.removePrefix(it).trimStart('/').ifBlank { "VGM" } }
            ?: normalized
    }

    private fun stableVgmTrackId(path: String): Long {
        var hash = 1125899906842597L
        path.lowercase(Locale.ROOT).forEach { char ->
            hash = 31L * hash + char.code
        }
        return -(hash and Long.MAX_VALUE).coerceAtLeast(1L)
    }
}

internal val VGM_EXTENSIONS =
    """
208 2dx 2dx9 3do 3ds 4 8 800 9tav a3c aa3 aaf aax abc abk acb acm acx ad adc adm adm2
adp adpcm adpcmx ads adw adx afc afs2 agsc ahv ahx ai aifc aix akb al al2 amb ams amx an2
ao ap apc apm as4 asbin asd asf asr ast at3 at9 atsl atsl3 atsl4 atslx atx aud audio audio_data
audiopkg aus awa awb awc awd awx b1s baa baf baka bank bao bar bcstm bcv bcwav bdm bfstm bfwav
bg00 bgm bgw bigrp bik bika binka bk2 bkh bkr blk bmdx bms bnk bnm bns bnsf bo2 brstm brstmspm
brwav brwsd bsnd btsnd bvg bwav bx cads caf cat cbd2 cbx cd cfn chd chk ckb ckd cks cnk cpk cps
crd csa csb csmp cvs cwav cxb cxk cxs d2 da data dax dbm dcs dct ddsp de2 dec dic diva dmsg drm
ds2 dsb dsf dsp dspw dtk dty dvi dyx e4x eam eas eda emff enm eno ens esf exa ezw fag fda filp
fish flx fsb fsv fwav fwse g1l gbts gca gcm gcub gcw ged genh gin gmd gms grn gsf gsp gtd gwb
gwm h4m hab hbd hca hd hd2 hd3 hdr hdt his hps hsf hvqm hwas hwb hwd hwx hx2 hx3 hxc hxd hxg
hxx iab iadp iap idmsf idsp idvi idwav idx idxma ifs ikm ild ilf ilv ima imc imf imx int is14
isb isd isws itl ivag ivaud ivb ivs ixa joe jstm k2sb ka1a kat kces kcey km9 kma kmx kno kns koe
kovs kraw ktac ktsl2asbin ktss kvs kwa l l00 laac lac3 ladpcm laif laifc laiff lasf lbin ldat ldt
lep lflac lin lm0 lm1 lm2 lm3 lm4 lm5 lm6 lm7 lmp2 lmp3 lmp4 lmpc logg lopus lp lpcm lpk lps lrmh
lse lsf lstm lwav lwd lwma mab mad map mc3 mca mcadpcm mcg mds mdsp med mhk mi4 mib mic mio mjb
mogg mon move mpds mpdsp mpf mps ms msa msb msd mse msf msh mss msv msvp msx mta mta2 mtaf mtt mul
mups mus musc musx mvb mwa mwv mxst myspd n64 naac ndp nds nfx nlsd no nop nps npsf nsa nsopus nub
nub2 nus3audio nus3bank nusnub nwa nwav nxa nxms nxopus nxse oga ogg_ ogl ogs ogv oma omu oor opu
opusnx opusx oto ovb owp p04 p08 p16 p1d p2a p2bt p3d paf past patch3audio pcm pdt phd pk pona pos
ps3 psb psf psh psn pth pwb qwv r rac rad rak ras raw rda res rkv rof rpgmvo rrds rsd rsf rsm rsnd
rsoundast rsoundsnd rsp rstm rvw rvws rwar rwav rws rwsd rwx rxx s14 s3s s3v sab sad saf sag sam
sap sb0 sb1 sb2 sb3 sb4 sb5 sb6 sb7 sbin sbk sbr sbv sc scd sch sd9 sdd sdf sdl sdp sdt sdx se se3
seb sed seg sem sf0 sfa sfl sfs sfx sgb sgd sgt shaa shsa sig skx slb sli sm0 sm1 sm2 sm3 sm4 sm5
sm6 sm7 smh smk smp smv sn0 snb snd snds sng sngw snr sns snu snz sod son sounds spc sph spk spm
sps spsd spsis14 spsis22 spt spw srcd sre srsa ss2 ssd ssf ssm ssp sspr sss ster sth stm str stream
strm sts sts_cp3 stv stx svag svg svs swag swar swav swd switch switch_audio sx sxd sxd2 sxd3 szd
szd1 szd3 tad tgq tgv thp tmx tra trk trs tsdse3 tsdse4 tun txth txtp u0 ue4opus ueba ueopus ulw
um3 usm utk uv v v0 va3 vab vag vai vam vas vb vbk vbx vca vcb vdm vds vgi vgm vgmstream vgs vgv
vh vid vig vis vm4 vms vmu voi vp6 vpk vs vsf vsv vxn w waa wac wad waf wam was wavc wave wavebatch
wavm wavx wax way wb wb2 wbd wbk wd wem wic wiive wip wlv wmw wp2 wpd wsd wsi wst wua wv2 wv6 wvd
wve wvp wvs wvx wxd wxv x x360audio xa xa2 xa30 xag xai xau xav xb xbw xen xhd xma xma2 xmd xms
xmu xmv xnb xopus xps xse xsew xsf xsh xss xst xvag xwav xwb xwc xwm xwma xws xwv ydsp ymf zic zsd
zsm zss zwv
    """.trimIndent()
        .split(Regex("\\s+"))
        .filter { it.isNotBlank() }
        .toSet()

private fun android.database.Cursor.getStringOrNull(column: Int): String? = if (column >= 0 && !isNull(column)) getString(column) else null

@Composable
fun MusicApp(
    openPlayerRequest: Int = 0,
    openViewUri: Uri? = null,
    onOpenViewUriConsumed: () -> Unit = {},
    viewModel: MusicViewModel = viewModel(),
) {
    val context = LocalContext.current
    val navigator = rememberMusicNavigator()
    val appUpdateRepository = remember(context) { AppUpdateRepository(context) }
    val permission = remember { audioPermission() }
    var permissionGranted by remember {
        mutableStateOf(hasLibraryPermission(context, permission))
    }
    var availableUpdate by remember { mutableStateOf<AppUpdateInfo?>(null) }
    var pendingUpdateDialog by remember { mutableStateOf<AppUpdateInfo?>(null) }
    var showVgmStoragePermissionDialog by rememberSaveable {
        mutableStateOf(needsManageExternalStoragePermission(context))
    }
    val manageStorageLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
            permissionGranted = hasLibraryPermission(context, permission)
            showVgmStoragePermissionDialog = needsManageExternalStoragePermission(context)
            viewModel.loadLibrary(permissionGranted)
        }
    val permissionLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
            permissionGranted = hasLibraryPermission(context, permission)
            if (permissionGranted) {
                viewModel.loadLibrary(true)
            } else if (needsManageExternalStoragePermission(context)) {
                manageStorageLauncher.launch(manageExternalStorageIntent(context))
            } else {
                viewModel.loadLibrary(false)
            }
        }
    val notificationPermission = remember { notificationPermission() }
    var notificationPermissionRequested by rememberSaveable { mutableStateOf(false) }
    val notificationPermissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }

    LaunchedEffect(permissionGranted) {
        viewModel.loadLibrary(permissionGranted)
    }

    LaunchedEffect(Unit) {
        showVgmStoragePermissionDialog = needsManageExternalStoragePermission(context)
    }

    LaunchedEffect(Unit) {
        val update = appUpdateRepository.checkForUpdate()
        if (update != null && !update.isSkipped) {
            availableUpdate = update
            pendingUpdateDialog = update
        }
    }

    LaunchedEffect(permissionGranted, notificationPermission) {
        if (
            permissionGranted &&
            notificationPermission != null &&
            !notificationPermissionRequested &&
            ContextCompat.checkSelfPermission(context, notificationPermission) != PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermissionRequested = true
            notificationPermissionLauncher.launch(notificationPermission)
        }
    }

    val library by viewModel.library.collectAsState()
    val playerState by viewModel.playerState.collectAsState()
    val preferences = remember(context) { MusicPreferences(context) }
    var fancyBackgroundEnabled by remember { mutableStateOf(preferences.loadFancyBackgroundEnabled()) }
    var youtubeMusicEnabled by remember { mutableStateOf(YtmFeature.isEnabled(context)) }
    var lastHomeTab by rememberSaveable { mutableStateOf(preferences.loadLastTab(HomeTab.Favorite.ordinal)) }
    var playlistEditMode by rememberSaveable { mutableStateOf(false) }
    var pendingDeleteTracks by remember { mutableStateOf(emptyList<Track>()) }
    val deleteRequestLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK) {
                viewModel.deleteTracksPermanently(pendingDeleteTracks)
            }
            pendingDeleteTracks = emptyList()
        }

    val importSuccessText = stringResource(R.string.import_success)
    val importFailedText = stringResource(R.string.import_failed)
    LaunchedEffect(Unit) {
        viewModel.importResult.collect { success ->
            Toast.makeText(context, if (success) importSuccessText else importFailedText, Toast.LENGTH_SHORT).show()
        }
    }
    var pendingExportText by remember { mutableStateOf<String?>(null) }
    var showYtmDisabledDialog by remember { mutableStateOf(false) }
    var isYtmLiked by remember { mutableStateOf(false) }
    val importPlaylistLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            uri?.let(viewModel::importPlaylist)
        }
    val exportPlaylistLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
            val text = pendingExportText
            pendingExportText = null
            if (uri != null && text != null) {
                context.contentResolver.openOutputStream(uri)?.use { output ->
                    output.write(text.toByteArray())
                }
            }
        }

    fun requestPermanentDelete(tracks: List<Track>) {
        val uniqueTracks = tracks.distinctBy { it.id }
        if (uniqueTracks.isEmpty()) return
        val contentUris = uniqueTracks.map { it.uri }.filter { it.scheme == "content" }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && contentUris.isNotEmpty()) {
            pendingDeleteTracks = uniqueTracks
            val request = MediaStore.createDeleteRequest(context.contentResolver, contentUris)
            deleteRequestLauncher.launch(IntentSenderRequest.Builder(request.intentSender).build())
        } else {
            viewModel.deleteTracksPermanently(uniqueTracks)
        }
    }

    fun shareTrack(track: Track) {
        val intent =
            Intent(Intent.ACTION_SEND).apply {
                type = "audio/*"
                putExtra(Intent.EXTRA_STREAM, track.uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        context.startActivity(Intent.createChooser(intent, null))
    }
    val hidePlayerSheet = navigator.currentRoute == MainRoute.Settings || playlistEditMode
    var playerExpandRequest by rememberSaveable { mutableIntStateOf(0) }
    var playerPlaylistExpandRequest by rememberSaveable { mutableIntStateOf(0) }
    val showFancyBackground =
        fancyBackgroundEnabled &&
            navigator.currentRoute != MainRoute.Settings &&
            playerState.currentTrack?.albumArtUri != null

    LaunchedEffect(openPlayerRequest) {
        if (openPlayerRequest > 0) {
            while (navigator.canGoBack()) {
                navigator.back()
            }
            playerExpandRequest = openPlayerRequest
        }
    }

    LaunchedEffect(openViewUri) {
        openViewUri?.let { uri ->
            viewModel.playExternalUri(uri)
            playerExpandRequest++
            onOpenViewUriConsumed()
        }
    }

    DisposableEffect(preferences) {
        val listener =
            SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
                fancyBackgroundEnabled = preferences.loadFancyBackgroundEnabled()
                youtubeMusicEnabled = YtmFeature.isEnabled(context)
            }
        preferences.registerSettingsListener(listener)
        onDispose { preferences.unregisterSettingsListener(listener) }
    }

    Surface(
        modifier = Modifier.fillMaxSize(),
        color = MaterialTheme.colorScheme.background,
    ) {
        Box(modifier = Modifier.fillMaxSize()) {
            if (showFancyBackground) {
                FancyAppBackground(
                    artwork = playerState.currentTrack?.albumArtUri,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.fillMaxSize(),
                )
            }
            CompositionLocalProvider(
                LocalAppUpdateBannerState provides
                    AppUpdateBannerState(
                        update = availableUpdate,
                        onClick = { pendingUpdateDialog = availableUpdate },
                    ),
            ) {
                MainScreen(
                    library = library,
                    navigator = navigator,
                    currentQueue = playerState.queue,
                    currentTrackId = playerState.currentTrack?.id,
                    fancyBackgroundEnabled = showFancyBackground,
                    onRequestPermission = {
                        if (ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED) {
                            permissionLauncher.launch(permission)
                        } else if (needsManageExternalStoragePermission(context)) {
                            manageStorageLauncher.launch(manageExternalStorageIntent(context))
                        } else {
                            permissionGranted = true
                            viewModel.loadLibrary(true)
                        }
                    },
                    onTrackClick = viewModel::playTrack,
                    onToggleFavorite = viewModel::toggleFavorite,
                    onToggleFavoriteItem = viewModel::toggleFavoriteItem,
                    onRescan = viewModel::rescanLibrary,
                    onHiddenFoldersChanged = viewModel::setHiddenFolders,
                    onImportPlaylist = {
                        importPlaylistLauncher.launch(
                            arrayOf(
                                "audio/x-mpegurl",
                                "application/vnd.apple.mpegurl",
                                "application/json",
                                "text/plain",
                                "*/*",
                            ),
                        )
                    },
                    onExportPlaylists = {
                        pendingExportText = viewModel.exportPlaylistsJson()
                        exportPlaylistLauncher.launch("playlists")
                    },
                    onCreatePlaylist = viewModel::createPlaylist,
                    onAddTracksToPlaylist = viewModel::addTracksToPlaylist,
                    onAddTracksToCurrentQueue = viewModel::addTracksToCurrentQueue,
                    onReplaceCurrentQueue = viewModel::replaceCurrentQueue,
                    onReplacePlaylistTracks = viewModel::replacePlaylistTracks,
                    onRenamePlaylist = viewModel::renamePlaylist,
                    onDeletePlaylists = viewModel::deletePlaylists,
                    onDeleteTracksPermanently = ::requestPermanentDelete,
                    onAddTracksToRoute = { tracks -> navigator.navigate(MainRoute.AddToTracks(tracks.map { it.id })) },
                    onAddTracksToCurrentQueueRoute = { navigator.navigate(MainRoute.AddTracksToCurrentQueue) },
                    onCurrentQueueTracksAdded = { playerPlaylistExpandRequest++ },
                    onPlaylistEditModeChanged = { playlistEditMode = it },
                    initialTabIndex = lastHomeTab,
                    onTabSelected = { tabIndex ->
                        lastHomeTab = tabIndex
                        preferences.saveLastTab(tabIndex)
                    },
                    youtubeMusicEnabled = youtubeMusicEnabled,
                    onYtmTrackClick = { song, queue ->
                        if (!viewModel.playYtmTrack(song, queue)) {
                            showYtmDisabledDialog = true
                        }
                    },
                )
            }

            // Check YTM liked status when track changes
            val currentYtmVideoId =
                playerState.currentTrack?.uri?.scheme == "ytm" &&
                    playerState.currentTrack
                        ?.uri
                        ?.host
                        ?.isNotBlank() == true
            LaunchedEffect(playerState.currentTrack?.id, currentYtmVideoId) {
                if (currentYtmVideoId) {
                    val videoId =
                        playerState.currentTrack
                            ?.uri
                            ?.host
                            .orEmpty()
                    if (videoId.isNotBlank()) {
                        isYtmLiked =
                            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                val accountRepository =
                                    me.ayra.music.ytm
                                        .YtmAccountRepository(context)
                                val cookie = accountRepository.getSelectedAccount()?.cookie.orEmpty()
                                if (cookie.isBlank()) {
                                    false
                                } else {
                                    val repo =
                                        me.ayra.music.ytm
                                            .YtmRepository(context)
                                    repo.isVideoLiked(videoId, cookie)
                                }
                            }
                    }
                } else {
                    isYtmLiked = false
                }
            }

            if (!hidePlayerSheet) {
                PlayerSheet(
                    playerState = playerState,
                    isFavorite = if (currentYtmVideoId) isYtmLiked else playerState.currentTrack?.id in library.favorites,
                    expandRequest = playerExpandRequest,
                    playlistExpandRequest = playerPlaylistExpandRequest,
                    onExpandRequestConsumed = { playerExpandRequest = 0 },
                    onPlaylistExpandRequestConsumed = { playerPlaylistExpandRequest = 0 },
                    onSettings = { navigator.navigate(MainRoute.Settings) },
                    onAddTo = { track -> navigator.navigate(MainRoute.AddToPlaylist(track.id)) },
                    onDeleteTrack = { track -> requestPermanentDelete(listOf(track)) },
                    onShareTrack = ::shareTrack,
                    onAlbum = { track ->
                        library.albums.firstOrNull { it.id == track.albumId }?.let { album ->
                            navigator.navigate(MainRoute.Album(album.id))
                        }
                    },
                    onArtist = { track ->
                        library.artists.firstOrNull { it.name == track.artist }?.let { artist ->
                            navigator.navigate(MainRoute.Artist(artist.name))
                        }
                    },
                    onChannelOutput = { navigator.navigate(MainRoute.Settings) },
                    onAddTracksToCurrentQueueRoute = { navigator.navigate(MainRoute.AddTracksToCurrentQueue) },
                    onReplaceCurrentQueue = viewModel::replaceCurrentQueue,
                    onToggleFavorite = {
                        val track = playerState.currentTrack
                        if (track != null && track.uri.scheme == "ytm" && track.uri.host?.isNotBlank() == true) {
                            if (!viewModel.toggleYtmLike(track.uri.host!!)) {
                                showYtmDisabledDialog = true
                            } else {
                                isYtmLiked = !isYtmLiked
                            }
                        } else {
                            track?.id?.let(viewModel::toggleFavorite)
                        }
                    },
                    onPlayPause = viewModel::togglePlayPause,
                    onPrevious = viewModel::previous,
                    onNext = viewModel::next,
                    onSeek = viewModel::seekTo,
                    onShuffle = viewModel::toggleShuffle,
                    onQueueTrackClick = { track -> viewModel.playTrack(track, playerState.queue) },
                    onRepeat = viewModel::toggleRepeat,
                    onSetSleepTimer = viewModel::setSleepTimer,
                    onCancelSleepTimer = viewModel::cancelSleepTimer,
                    collapsedBottomPadding =
                        if (youtubeMusicEnabled && navigator.currentRoute.isMainTab) {
                            run {
                                val density = LocalDensity.current
                                with(density) { WindowInsets.navigationBars.getBottom(this).toDp() + 8.dp + MINI_PLAYER_HEIGHT }
                            }
                        } else {
                            run {
                                val density = LocalDensity.current
                                with(density) { WindowInsets.navigationBars.getBottom(this).toDp() + 8.dp }
                            }
                        },
                )
            }
        }
    }

    pendingUpdateDialog?.let { update ->
        AppUpdateDialog(
            update = update,
            onDismiss = { pendingUpdateDialog = null },
            onSkipVersion = {
                appUpdateRepository.skipVersion(update.version)
                availableUpdate = null
                pendingUpdateDialog = null
            },
        )
    }

    if (showVgmStoragePermissionDialog) {
        AlertDialog(
            onDismissRequest = { showVgmStoragePermissionDialog = false },
            title = { Text(context.getString(R.string.full_file_access_required)) },
            text = { Text(context.getString(R.string.full_file_access_required_subtitle)) },
            confirmButton = {
                TextButton(onClick = { manageStorageLauncher.launch(manageExternalStorageIntent(context)) }) {
                    Text(context.getString(R.string.grant_permission))
                }
            },
            dismissButton = {
                TextButton(onClick = { showVgmStoragePermissionDialog = false }) {
                    Text(context.getString(R.string.cancel))
                }
            },
        )
    }

    if (showYtmDisabledDialog) {
        AlertDialog(
            onDismissRequest = { showYtmDisabledDialog = false },
            title = { Text(stringResource(R.string.youtube_music_disabled)) },
            text = { Text(stringResource(R.string.youtube_music_disabled_message)) },
            confirmButton = {
                TextButton(onClick = { showYtmDisabledDialog = false }) {
                    Text(context.getString(R.string.ok))
                }
            },
        )
    }
}

@Composable
private fun FancyAppBackground(
    artwork: Uri?,
    tint: Color,
    modifier: Modifier = Modifier,
) {
    if (artwork == null) return
    Box(modifier = modifier.background(MaterialTheme.colorScheme.background)) {
        val context = LocalContext.current
        val request =
            remember(artwork) {
                ImageRequest
                    .Builder(context)
                    .data(artwork)
                    .size(96)
                    .build()
            }
        AsyncImage(
            model = request,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier =
                Modifier
                    .fillMaxSize()
                    .blur(36.dp)
                    .alpha(0.22f),
        )
    }
}

private fun audioPermission(): String =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.READ_MEDIA_AUDIO
    } else {
        Manifest.permission.READ_EXTERNAL_STORAGE
    }

private fun hasLibraryPermission(
    context: Context,
    audioPermission: String,
): Boolean {
    val audioGranted = ContextCompat.checkSelfPermission(context, audioPermission) == PackageManager.PERMISSION_GRANTED
    return audioGranted && !needsManageExternalStoragePermission(context)
}

private fun needsManageExternalStoragePermission(context: Context): Boolean =
    BuildConfig.IS_VGM_BUILD &&
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
        !Environment.isExternalStorageManager()

private fun manageExternalStorageIntent(context: Context): Intent =
    Intent(
        Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
        Uri.parse("package:${context.packageName}"),
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

private fun notificationPermission(): String? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.POST_NOTIFICATIONS
    } else {
        null
    }
AYRA_OFYGIWSGZP

mkdir -p "$(dirname app/src/main/java/me/ayra/music/ui/home/HomeScreens.kt)"
cat > app/src/main/java/me/ayra/music/ui/home/HomeScreens.kt <<'AYRA_YJBXCBEGCL'
package me.ayra.music.ui.home

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.AccountTree
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DragIndicator
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.FolderCopy
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SnippetFolder
import androidx.compose.material.icons.filled.Sort
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeStyle
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.launch
import me.ayra.music.AlbumGroup
import me.ayra.music.ArtistGroup
import me.ayra.music.FavoriteType
import me.ayra.music.FolderGroup
import me.ayra.music.LibraryState
import me.ayra.music.PlaylistGroup
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.ui.components.BouncyDropdownMenu
import me.ayra.music.ui.components.BouncyDropdownMenuItem
import me.ayra.music.ui.navigation.MainRoute
import me.ayra.music.ui.navigation.MusicNavigator
import me.ayra.music.ui.navigation.isMainTab
import me.ayra.music.ui.player.AlbumArt
import me.ayra.music.ui.settings.SettingsScreen
import me.ayra.music.util.MusicPreferences
import me.ayra.music.ytm.YtmFeature
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

enum class HomeTab(
    @StringRes val labelRes: Int,
) {
    Favorite(R.string.favorite),
    Playlist(R.string.playlist),
    Track(R.string.track),
    Album(R.string.album),
    Artist(R.string.artist),
    Folder(R.string.folder),
}

private object YtmLikedMusicCache {
    private var cachedPlaylist: me.ayra.music.ytm.YtmPlaylist? = null
    private var fetchAttempted = false

    fun get(): me.ayra.music.ytm.YtmPlaylist? = cachedPlaylist

    fun set(playlist: me.ayra.music.ytm.YtmPlaylist?) {
        if (playlist != null) {
            cachedPlaylist = playlist
            fetchAttempted = true
        }
    }

    fun hasAttemptedFetch(): Boolean = fetchAttempted
}

private enum class TrackSort(
    @StringRes val labelRes: Int,
) {
    Name(R.string.name),
    DateAdded(R.string.date_added),
    Artist(R.string.artist),
}

private enum class AlbumSort(
    @StringRes val labelRes: Int,
) {
    Release(R.string.sort_release),
    Name(R.string.name),
    Artist(R.string.artist),
}

private enum class ArtistSort(
    @StringRes val labelRes: Int,
) {
    Name(R.string.name),
    DateAdded(R.string.date_added),
}

private enum class FolderSort(
    @StringRes val labelRes: Int,
) {
    Name(R.string.name),
    DateAdded(R.string.date_added),
}

private enum class FolderViewMode(
    @StringRes val labelRes: Int,
) {
    Folder(R.string.folder),
    Tree(R.string.folder_view_tree),
}

private enum class PlaylistSort(
    @StringRes val labelRes: Int,
) {
    CustomOrder(R.string.custom_order),
    Name(R.string.name),
    Artist(R.string.artist),
}

private enum class PlaylistListSort(
    @StringRes val labelRes: Int,
) {
    DateAdded(R.string.date_added),
    Name(R.string.name),
    DatePlayed(R.string.sort_date_played),
}

private enum class SelectPickerTab {
    Track,
    Album,
    Artist,
    Folder,
}

private enum class SubParentSort(
    @StringRes val labelRes: Int,
) {
    Name(R.string.name),
    DateAdded(R.string.date_added),
}

private const val SORT_TRACK = "track"
private const val SORT_ALBUM = "album"
private const val SORT_ARTIST = "artist"
private const val SORT_FOLDER = "folder"
private const val FOLDER_VIEW_MODE = "folder_view_mode"
private const val SORT_PLAYLIST_LIST = "playlist_list"
private const val SORT_PLAYLIST_PREFIX = "playlist_"
private const val CUSTOM_PLAYLIST_PREFIX = "custom-"
private const val SORT_SUB_PARENT_PREFIX = "sub_parent_"
private const val PLAYLIST_RECENTLY_ADDED = "recently-added"
private const val PLAYLIST_MOST_PLAYED = "most-played"
private const val PLAYLIST_JUST_PLAYED = "just-played"
private const val PLAYLIST_FAVORITE_TRACK = "favorite-track"
private const val FOLDER_TREE_INTERNAL = "Internal storage"
private const val FOLDER_TREE_MICRO_SD = "Micro SD"
private const val FOLDER_TREE_EXTERNAL = "External storage"
private const val FOLDER_TREE_NAV_DUR = 280
private const val ALBUM_SNAP_EXPAND_THRESHOLD = 0.35f
private const val ALBUM_SNAP_FLING_DELTA_PX = 72
const val FANCY_TAB_CONTENT_ALPHA = 0.5f
private const val FANCY_TAB_CONTENT_ALPHA_TRANSPARENT = 0.0f
private val HOME_TAB_WIDTH = 84.dp
private val MINI_PLAYER_RESERVED_BOTTOM = 116.dp
private val LocalFancyTabContentBackground = staticCompositionLocalOf { false }
private val FOLDER_TREE_ROOT_ORDER = listOf(FOLDER_TREE_INTERNAL, FOLDER_TREE_MICRO_SD, FOLDER_TREE_EXTERNAL)

private data class AlphabetIndex(
    val letter: Char,
    val position: Int,
)

private data class FolderTreeEntry(
    val root: String,
    val segments: List<String>,
    val folder: FolderGroup,
)

private data class FolderTreeNode(
    val key: String,
    val name: String,
    val subtitle: String,
    val tracks: List<Track>,
)

private fun MainRoute.saveableStateKey(searchStateVersion: Int): String =
    when (this) {
        MainRoute.Home -> "home"
        MainRoute.Youtube -> "youtube"
        MainRoute.YoutubeLibrary -> "youtube-library"
        MainRoute.Search -> "search:$searchStateVersion"
        is MainRoute.SearchTracks -> "search-tracks:$query"
        is MainRoute.SearchArtists -> "search-artists:$query"
        is MainRoute.SearchAlbums -> "search-albums:$query"
        MainRoute.Settings -> "settings"
        is MainRoute.Album -> "album:$id"
        is MainRoute.Artist -> "artist:$name"
        is MainRoute.Folder -> "folder:$path"
        is MainRoute.Playlist -> "playlist:$id"
        is MainRoute.SelectPlaylistTracks -> "select-playlist-tracks:$name"
        is MainRoute.AddTracksToPlaylist -> "add-tracks-to-playlist:$id"
        MainRoute.AddTracksToCurrentQueue -> "add-tracks-to-current-queue"
        is MainRoute.AddToPlaylist -> "add-to-playlist:$trackId"
        is MainRoute.AddToTracks -> "add-to-tracks:${trackIds.joinToString(",")}"
        is MainRoute.YtmArtist -> "ytm-artist:$browseId"
        is MainRoute.YtmAlbum -> "ytm-album:$browseId"
        is MainRoute.YtmPlaylist -> "ytm-playlist:$browseId"
    }

@OptIn(ExperimentalAnimationApi::class, ExperimentalSharedTransitionApi::class)
@Composable
fun MainScreen(
    library: LibraryState,
    navigator: MusicNavigator,
    currentQueue: List<Track>,
    currentTrackId: Long?,
    fancyBackgroundEnabled: Boolean = false,
    onRequestPermission: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    onToggleFavorite: (Long) -> Unit,
    onToggleFavoriteItem: (String, String) -> Unit,
    onRescan: () -> Unit,
    onHiddenFoldersChanged: (Set<String>) -> Unit,
    onImportPlaylist: () -> Unit,
    onExportPlaylists: () -> Unit,
    onCreatePlaylist: (String, List<Track>) -> Unit,
    onAddTracksToPlaylist: (String, List<Track>) -> Unit,
    onAddTracksToCurrentQueue: (List<Track>) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onReplacePlaylistTracks: (String, List<Track>) -> Unit,
    onRenamePlaylist: (String, String) -> Unit,
    onDeletePlaylists: (List<String>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onCurrentQueueTracksAdded: () -> Unit,
    onPlaylistEditModeChanged: (Boolean) -> Unit,
    initialTabIndex: Int,
    onTabSelected: (Int) -> Unit,
    youtubeMusicEnabled: Boolean = false,
    onYtmTrackClick: (me.ayra.music.ytm.YtmSong, List<me.ayra.music.ytm.YtmSong>) -> Unit = { _, _ -> },
) {
    val context = LocalContext.current
    val currentRoute = navigator.currentRoute
    val detailStateHolder = rememberSaveableStateHolder()
    val homeStateHolder = rememberSaveableStateHolder()
    var searchStateVersion by rememberSaveable { mutableIntStateOf(0) }
    var usePopTransition by remember { mutableStateOf(false) }
    var trackMenuTrack by remember { mutableStateOf<Track?>(null) }
    var deleteMenuTrack by remember { mutableStateOf<Track?>(null) }
    val navigationHazeState = rememberHazeState()
    var isInEditMode by remember { mutableStateOf(false) }

    fun navigate(route: MainRoute) {
        usePopTransition = false
        navigator.navigate(route)
    }

    fun back() {
        val leavingRoute = navigator.currentRoute
        usePopTransition = true
        navigator.back()
        if (leavingRoute == MainRoute.Search) {
            searchStateVersion += 1
            detailStateHolder.removeState(leavingRoute.saveableStateKey(searchStateVersion - 1))
        }
    }

    BackHandler(enabled = navigator.canGoBack()) { back() }

    SharedTransitionLayout {
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(if (fancyBackgroundEnabled) Color.Transparent else MaterialTheme.colorScheme.background)
                    .windowInsetsPadding(WindowInsets.statusBars),
        ) {
            androidx.compose.animation.AnimatedVisibility(
                visible = currentRoute == MainRoute.Home,
                enter = fadeIn(animationSpec = tween(290)),
                exit = fadeOut(animationSpec = tween(290)),
                label = "home-host",
            ) {
                CompositionLocalProvider(LocalFancyTabContentBackground provides fancyBackgroundEnabled) {
                    homeStateHolder.SaveableStateProvider("home") {
                        HomeScreen(
                            library = library,
                            sharedTransitionScope = this@SharedTransitionLayout,
                            animatedVisibilityScope = this,
                            currentTrackId = currentTrackId,
                            onRequestPermission = onRequestPermission,
                            onSettings = { navigate(MainRoute.Settings) },
                            onTrackClick = onTrackClick,
                            onToggleFavorite = onToggleFavorite,
                            onToggleFavoriteItem = onToggleFavoriteItem,
                            onFolderClick = { navigate(MainRoute.Folder(it.path)) },
                            onAlbumClick = { navigate(MainRoute.Album(it.id)) },
                            onArtistClick = { navigate(MainRoute.Artist(it.name)) },
                            onPlaylistClick = { navigate(MainRoute.Playlist(it.id)) },
                            onCreatePlaylist = { navigate(MainRoute.SelectPlaylistTracks(it)) },
                            onSearch = { navigate(MainRoute.Search) },
                            youtubeMusicEnabled = youtubeMusicEnabled,
                            onReplaceCurrentQueue = onReplaceCurrentQueue,
                            onRenamePlaylist = onRenamePlaylist,
                            onDeletePlaylists = onDeletePlaylists,
                            onDeleteTracksPermanently = onDeleteTracksPermanently,
                            onAddTracksToRoute = onAddTracksToRoute,
                            onPlaylistEditModeChanged = {
                                isInEditMode = it
                                onPlaylistEditModeChanged(it)
                            },
                            onTrackMenu = { trackMenuTrack = it },
                            initialTabIndex = initialTabIndex,
                            onTabSelected = onTabSelected,
                            onNavigate = { navigate(it) },
                            modifier = Modifier.fillMaxSize().hazeSource(navigationHazeState),
                        )
                    }
                }
            }

            AnimatedContent(
                targetState = currentRoute,
                transitionSpec = {
                    if (usePopTransition) {
                        modernPopEnter() togetherWith modernPopExit()
                    } else {
                        modernEnter() togetherWith modernExit()
                    }.using(SizeTransform(clip = false))
                },
                label = "detail-nav",
            ) { route ->
                detailStateHolder.SaveableStateProvider(route.saveableStateKey(searchStateVersion)) {
                    CompositionLocalProvider(
                        LocalFancyTabContentBackground provides (fancyBackgroundEnabled && route != MainRoute.Settings),
                    ) {
                        DetailHost(
                            route = route,
                            library = library,
                            currentQueue = currentQueue,
                            sharedTransitionScope = this@SharedTransitionLayout,
                            animatedVisibilityScope = this,
                            currentTrackId = currentTrackId,
                            onBack = { back() },
                            onSettings = { navigate(MainRoute.Settings) },
                            onSearch = { navigate(MainRoute.Search) },
                            onTrackClick = onTrackClick,
                            onToggleFavorite = onToggleFavorite,
                            onToggleFavoriteItem = onToggleFavoriteItem,
                            onRescan = onRescan,
                            onHiddenFoldersChanged = onHiddenFoldersChanged,
                            onImportPlaylist = onImportPlaylist,
                            onExportPlaylists = onExportPlaylists,
                            onShowAllTracks = { navigate(MainRoute.SearchTracks(it)) },
                            onShowAllArtists = { navigate(MainRoute.SearchArtists(it)) },
                            onShowAllAlbums = { navigate(MainRoute.SearchAlbums(it)) },
                            onAlbumClick = { navigate(MainRoute.Album(it.id)) },
                            onArtistClick = { navigate(MainRoute.Artist(it.name)) },
                            onAddTracksToPlaylistRoute = { navigate(MainRoute.AddTracksToPlaylist(it)) },
                            onCreatePlaylistRoute = { navigate(MainRoute.SelectPlaylistTracks(it)) },
                            onCreatePlaylist = onCreatePlaylist,
                            onAddTracksToPlaylist = onAddTracksToPlaylist,
                            onAddTracksToCurrentQueue = onAddTracksToCurrentQueue,
                            onReplaceCurrentQueue = onReplaceCurrentQueue,
                            onReplacePlaylistTracks = onReplacePlaylistTracks,
                            onRenamePlaylist = onRenamePlaylist,
                            onDeletePlaylists = onDeletePlaylists,
                            onDeleteTracksPermanently = onDeleteTracksPermanently,
                            onAddTracksToRoute = onAddTracksToRoute,
                            onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                            onCurrentQueueTracksAdded = onCurrentQueueTracksAdded,
                            onPlaylistEditModeChanged = onPlaylistEditModeChanged,
                            onTrackMenu = { trackMenuTrack = it },
                            youtubeMusicEnabled = youtubeMusicEnabled,
                            fancyBackgroundEnabled = fancyBackgroundEnabled,
                            onNavigate = { navigate(it) },
                            onYtmTrackClick = onYtmTrackClick,
                            onPlaylistClick = { navigate(MainRoute.Playlist(it.id)) },
                            modifier = Modifier.fillMaxSize().hazeSource(navigationHazeState),
                        )
                    }
                }
            }
            AnimatedVisibility(
                visible = youtubeMusicEnabled && currentRoute.isMainTab && !isInEditMode,
                enter = slideInVertically(initialOffsetY = { it }),
                exit = slideOutVertically(targetOffsetY = { it }),
                modifier = Modifier.align(Alignment.BottomCenter),
            ) {
                YtmFeature.BottomNavigation(
                    currentRoute = currentRoute,
                    onRouteSelected = { route ->
                        usePopTransition = false
                        navigator.replaceRoot(route)
                    },
                    hazeState = navigationHazeState,
                    modifier = Modifier,
                )
            }
            trackMenuTrack?.let { track ->
                TrackActionSheet(
                    track = track,
                    onDismiss = { trackMenuTrack = null },
                    onAdd = {
                        trackMenuTrack = null
                        onAddTracksToRoute(listOf(track))
                    },
                    onDelete = {
                        trackMenuTrack = null
                        deleteMenuTrack = track
                    },
                    onShare = {
                        trackMenuTrack = null
                        shareTracks(context, listOf(track))
                    },
                    onAlbum = {
                        trackMenuTrack = null
                        library.albums.firstOrNull { it.id == track.albumId }?.let { navigate(MainRoute.Album(it.id)) }
                    },
                    onArtist = {
                        trackMenuTrack = null
                        library.artists.firstOrNull { it.name == track.artist }?.let { navigate(MainRoute.Artist(it.name)) }
                    },
                )
            }
            deleteMenuTrack?.let { track ->
                ConfirmPermanentDeleteDialog(
                    onConfirm = {
                        deleteMenuTrack = null
                        onDeleteTracksPermanently(listOf(track))
                    },
                    onDismiss = { deleteMenuTrack = null },
                )
            }
        }
    }
}

@Composable
private fun DetailHost(
    route: MainRoute,
    library: LibraryState,
    currentQueue: List<Track>,
    sharedTransitionScope: SharedTransitionScope,
    animatedVisibilityScope: AnimatedVisibilityScope,
    currentTrackId: Long?,
    onBack: () -> Unit,
    onSettings: () -> Unit,
    onSearch: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    onToggleFavorite: (Long) -> Unit,
    onToggleFavoriteItem: (String, String) -> Unit,
    onRescan: () -> Unit,
    onHiddenFoldersChanged: (Set<String>) -> Unit,
    onImportPlaylist: () -> Unit,
    onExportPlaylists: () -> Unit,
    onShowAllTracks: (String) -> Unit,
    onShowAllArtists: (String) -> Unit,
    onShowAllAlbums: (String) -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    onArtistClick: (ArtistGroup) -> Unit,
    onAddTracksToPlaylistRoute: (String) -> Unit,
    onCreatePlaylistRoute: (String) -> Unit,
    onCreatePlaylist: (String, List<Track>) -> Unit,
    onAddTracksToPlaylist: (String, List<Track>) -> Unit,
    onAddTracksToCurrentQueue: (List<Track>) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onReplacePlaylistTracks: (String, List<Track>) -> Unit,
    onRenamePlaylist: (String, String) -> Unit,
    onDeletePlaylists: (List<String>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onCurrentQueueTracksAdded: () -> Unit,
    onPlaylistEditModeChanged: (Boolean) -> Unit,
    onTrackMenu: (Track) -> Unit,
    youtubeMusicEnabled: Boolean,
    fancyBackgroundEnabled: Boolean,
    onNavigate: (MainRoute) -> Unit = {},
    onYtmTrackClick: (me.ayra.music.ytm.YtmSong, List<me.ayra.music.ytm.YtmSong>) -> Unit = { _, _ -> },
    onPlaylistClick: (PlaylistGroup) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    when (route) {
        MainRoute.Home -> {
            Box(modifier = modifier)
        }

        MainRoute.Youtube,
        MainRoute.YoutubeLibrary,
        -> {
            YtmFeature.RouteHost(
                route = route,
                library = library,
                onSettings = onSettings,
                onNavigate = onNavigate,
                onYtmTrackClick = onYtmTrackClick,
                onPlaylistClick = onPlaylistClick,
                fancyBackgroundEnabled = fancyBackgroundEnabled,
                modifier = modifier,
            )
        }

        MainRoute.Search -> {
            SearchScreen(
                library = library,
                onBack = onBack,
                youtubeMusicEnabled = youtubeMusicEnabled,
                onTrackClick = onTrackClick,
                currentTrackId = currentTrackId,
                onTrackMenu = onTrackMenu,
                onShowAllTracks = onShowAllTracks,
                onShowAllArtists = onShowAllArtists,
                onShowAllAlbums = onShowAllAlbums,
                onArtistClick = onArtistClick,
                onAlbumClick = onAlbumClick,
                onNavigate = onNavigate,
                onYtmTrackClick = onYtmTrackClick,
                modifier = modifier,
            )
        }

        is MainRoute.SearchTracks -> {
            SearchTrackResultsScreen(
                query = route.query,
                library = library,
                onBack = onBack,
                onTrackClick = onTrackClick,
                currentTrackId = currentTrackId,
                onTrackMenu = onTrackMenu,
                modifier = modifier,
            )
        }

        is MainRoute.SearchArtists -> {
            SearchArtistResultsScreen(
                query = route.query,
                library = library,
                onBack = onBack,
                onArtistClick = onArtistClick,
                modifier = modifier,
            )
        }

        is MainRoute.SearchAlbums -> {
            SearchAlbumResultsScreen(
                query = route.query,
                library = library,
                onBack = onBack,
                onAlbumClick = onAlbumClick,
                modifier = modifier,
            )
        }

        MainRoute.Settings -> {
            SettingsScreen(
                onBack = onBack,
                library = library,
                onRescan = onRescan,
                onHiddenFoldersChanged = onHiddenFoldersChanged,
                onImportPlaylist = onImportPlaylist,
                onExportPlaylists = onExportPlaylists,
                modifier = modifier,
            )
        }

        is MainRoute.Album -> {
            val album = library.albums.firstOrNull { it.id == route.id }
            if (album == null) {
                Box(modifier = modifier)
            } else {
                AlbumDetailScreen(
                    album = album,
                    onBack = onBack,
                    onSettings = onSettings,
                    onSearch = onSearch,
                    onTrackClick = onTrackClick,
                    currentTrackId = currentTrackId,
                    onTrackMenu = onTrackMenu,
                    sharedTransitionScope = sharedTransitionScope,
                    animatedVisibilityScope = animatedVisibilityScope,
                    isFavorite = library.isFavoriteItem(FavoriteType.Album, album.id.toString()),
                    onToggleFavorite = { onToggleFavoriteItem(FavoriteType.Album, album.id.toString()) },
                    modifier = modifier,
                )
            }
        }

        is MainRoute.Artist -> {
            val artist = library.artists.firstOrNull { it.name == route.name }
            if (artist == null) {
                Box(modifier = modifier)
            } else {
                ArtistDetailScreen(
                    artist = artist,
                    albums = library.albums.filter { albumGroup -> albumGroup.tracks.any { it.artist == artist.name } },
                    onBack = onBack,
                    onSettings = onSettings,
                    onSearch = onSearch,
                    onTrackClick = onTrackClick,
                    currentTrackId = currentTrackId,
                    onTrackMenu = onTrackMenu,
                    onAlbumClick = onAlbumClick,
                    isFavorite = library.isFavoriteItem(FavoriteType.Artist, artist.name),
                    onToggleFavorite = { onToggleFavoriteItem(FavoriteType.Artist, artist.name) },
                    modifier = modifier,
                )
            }
        }

        is MainRoute.Folder -> {
            val folder = library.folders.firstOrNull { it.path == route.path }
            if (folder == null) {
                Box(modifier = modifier)
            } else {
                FolderDetailScreen(
                    folder = folder,
                    favorites = library.favorites,
                    onBack = onBack,
                    onSettings = onSettings,
                    onSearch = onSearch,
                    onTrackClick = onTrackClick,
                    currentTrackId = currentTrackId,
                    onTrackMenu = onTrackMenu,
                    onToggleFavorite = onToggleFavorite,
                    isFavorite = library.isFavoriteItem(FavoriteType.Folder, folder.path),
                    onToggleFolderFavorite = { onToggleFavoriteItem(FavoriteType.Folder, folder.path) },
                    modifier = modifier,
                )
            }
        }

        is MainRoute.Playlist -> {
            val playlist = library.findPlaylist(route.id)
            if (playlist == null) {
                Box(modifier = modifier)
            } else {
                PlaylistDetailScreen(
                    playlist = playlist,
                    onBack = onBack,
                    onTrackClick = onTrackClick,
                    currentTrackId = currentTrackId,
                    onTrackMenu = onTrackMenu,
                    isFavorite = library.isFavoriteItem(FavoriteType.Playlist, playlist.id),
                    onToggleFavorite = { onToggleFavoriteItem(FavoriteType.Playlist, playlist.id) },
                    onAddTracks = { onAddTracksToPlaylistRoute(playlist.id) },
                    onEditModeChanged = onPlaylistEditModeChanged,
                    onReplaceCurrentQueue = onReplaceCurrentQueue,
                    onReplacePlaylistTracks = { tracks -> onReplacePlaylistTracks(playlist.id, tracks) },
                    onRenamePlaylist = { name -> onRenamePlaylist(playlist.id, name) },
                    onSettings = onSettings,
                    onAddTracksToRoute = onAddTracksToRoute,
                    modifier = modifier,
                )
            }
        }

        is MainRoute.SelectPlaylistTracks -> {
            SelectTrackScreen(
                title = route.name,
                tracks = library.tracks,
                onBack = onBack,
                onDone = { selected ->
                    onCreatePlaylist(route.name, selected)
                    onBack()
                },
                modifier = modifier,
            )
        }

        is MainRoute.AddTracksToPlaylist -> {
            val playlist = library.findPlaylist(route.id)
            SelectTrackScreen(
                title = playlist?.title ?: stringResource(R.string.add_tracks),
                tracks = library.tracks,
                onBack = onBack,
                onDone = { selected ->
                    onAddTracksToPlaylist(route.id, selected)
                    onBack()
                },
                modifier = modifier,
            )
        }

        MainRoute.AddTracksToCurrentQueue -> {
            SelectTrackScreen(
                title = stringResource(R.string.add_tracks),
                tracks = library.tracks,
                onBack = onBack,
                onDone = { selected ->
                    onAddTracksToCurrentQueue(selected)
                    onBack()
                    onCurrentQueueTracksAdded()
                },
                modifier = modifier,
            )
        }

        is MainRoute.AddToPlaylist -> {
            val track = library.tracks.firstOrNull { it.id == route.trackId }
            AddToPlaylistScreen(
                tracks = listOfNotNull(track),
                playlists = library.playlists,
                currentQueue = currentQueue,
                isFavorite = track != null && track.id in library.favorites,
                onBack = onBack,
                onCreatePlaylist = { name ->
                    track?.let { onCreatePlaylist(name, listOf(it)) }
                    onBack()
                },
                onAddToCurrent = {
                    track?.let { onAddTracksToCurrentQueue(listOf(it)) }
                    onBack()
                },
                onToggleFavorite = {
                    track?.id?.let(onToggleFavorite)
                    onBack()
                },
                onAdd = { playlist ->
                    track?.let { onAddTracksToPlaylist(playlist.id, listOf(it)) }
                    onBack()
                },
                modifier = modifier,
            )
        }

        is MainRoute.AddToTracks -> {
            val selectedTracks = route.trackIds.mapNotNull { id -> library.tracks.firstOrNull { it.id == id } }
            AddToPlaylistScreen(
                tracks = selectedTracks,
                playlists = library.playlists,
                currentQueue = currentQueue,
                isFavorite = selectedTracks.size == 1 && selectedTracks.first().id in library.favorites,
                onBack = onBack,
                onCreatePlaylist = { name ->
                    onCreatePlaylist(name, selectedTracks)
                    onBack()
                },
                onAddToCurrent = {
                    onAddTracksToCurrentQueue(selectedTracks)
                    onBack()
                },
                onToggleFavorite = {
                    selectedTracks.singleOrNull()?.id?.let(onToggleFavorite)
                    onBack()
                },
                onAdd = { playlist ->
                    onAddTracksToPlaylist(playlist.id, selectedTracks)
                    onBack()
                },
                modifier = modifier,
            )
        }

        is MainRoute.YtmArtist -> {
            me.ayra.music.ytm.YtmDetailPlaceholder(
                route = route,
                onBack = onBack,
                modifier = modifier,
            )
        }

        is MainRoute.YtmAlbum -> {
            me.ayra.music.ytm.YtmAlbumDetailScreen(
                browseId = route.browseId,
                onBack = onBack,
                onTrackClick = onYtmTrackClick,
                fancyBackgroundEnabled = fancyBackgroundEnabled,
                modifier = modifier,
            )
        }

        is MainRoute.YtmPlaylist -> {
            me.ayra.music.ytm.YtmPlaylistDetailScreen(
                browseId = route.browseId,
                onBack = onBack,
                onTrackClick = onYtmTrackClick,
                fancyBackgroundEnabled = fancyBackgroundEnabled,
                modifier = modifier,
            )
        }
    }
}

@Composable
private fun HomeScreen(
    library: LibraryState,
    sharedTransitionScope: SharedTransitionScope,
    animatedVisibilityScope: AnimatedVisibilityScope,
    currentTrackId: Long?,
    onRequestPermission: () -> Unit,
    onSettings: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    onToggleFavorite: (Long) -> Unit,
    onToggleFavoriteItem: (String, String) -> Unit,
    onFolderClick: (FolderGroup) -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    onArtistClick: (ArtistGroup) -> Unit,
    onPlaylistClick: (PlaylistGroup) -> Unit,
    onCreatePlaylist: (String) -> Unit,
    onSearch: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onRenamePlaylist: (String, String) -> Unit,
    onDeletePlaylists: (List<String>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onPlaylistEditModeChanged: (Boolean) -> Unit,
    onTrackMenu: (Track) -> Unit,
    initialTabIndex: Int,
    onTabSelected: (Int) -> Unit,
    youtubeMusicEnabled: Boolean,
    onNavigate: (MainRoute) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val tabs = HomeTab.entries
    val restoredTab = initialTabIndex.coerceIn(tabs.indices)
    val pagerState = rememberPagerState(initialPage = restoredTab) { tabs.size }
    val coroutineScope = rememberCoroutineScope()
    val tabListState = rememberLazyListState(initialFirstVisibleItemIndex = restoredTab)
    val density = LocalDensity.current
    val tabWidthPx = with(density) { HOME_TAB_WIDTH.roundToPx() }
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var playlistEditMode by rememberSaveable { mutableStateOf(false) }
    var contentEditMode by rememberSaveable { mutableStateOf(false) }
    var selectedPlaylistIds by rememberSaveable { mutableStateOf(emptyList<String>()) }
    var contentEditSelectedCount by rememberSaveable { mutableIntStateOf(0) }
    var contentEditAllSelected by rememberSaveable { mutableStateOf(false) }
    var contentEditSelectAllRequest by rememberSaveable { mutableIntStateOf(0) }
    var contentEditStartRequest by rememberSaveable { mutableIntStateOf(0) }
    var contentEditStartTab by rememberSaveable { mutableStateOf<HomeTab?>(null) }
    var isTreeMode by rememberSaveable { mutableStateOf(false) }
    val customPlaylists =
        remember(library.playlists) {
            library.playlists.filter { it.id.startsWith(CUSTOM_PLAYLIST_PREFIX) }
        }
    val isPlaylistTab = pagerState.currentPage == HomeTab.Playlist.ordinal

    LaunchedEffect(pagerState.currentPage) {
        onTabSelected(pagerState.currentPage)
    }

    val anyEditMode = playlistEditMode || contentEditMode
    val editSelectedCount = if (playlistEditMode) selectedPlaylistIds.size else contentEditSelectedCount
    val editAllSelected =
        if (playlistEditMode) {
            customPlaylists.isNotEmpty() && selectedPlaylistIds.size == customPlaylists.size
        } else {
            contentEditAllSelected
        }

    LaunchedEffect(anyEditMode) {
        onPlaylistEditModeChanged(anyEditMode)
        if (!playlistEditMode) selectedPlaylistIds = emptyList()
        if (!contentEditMode) {
            contentEditSelectedCount = 0
            contentEditAllSelected = false
        } else {
            contentEditStartTab = null
        }
    }

    LaunchedEffect(isPlaylistTab) {
        if (!isPlaylistTab && playlistEditMode) {
            playlistEditMode = false
        }
    }

    BackHandler(enabled = playlistEditMode) {
        playlistEditMode = false
    }

    LaunchedEffect(pagerState, tabListState, tabWidthPx) {
        snapshotFlow { pagerState.currentPage + pagerState.currentPageOffsetFraction }
            .collect { rawPosition ->
                if (!tabListState.isScrollInProgress) {
                    val tabPosition = rawPosition.coerceIn(0f, tabs.lastIndex.toFloat())
                    val itemIndex = floor(tabPosition).toInt().coerceIn(0, tabs.lastIndex)
                    val itemOffset = ((tabPosition - itemIndex) * tabWidthPx).roundToInt()
                    tabListState.scrollToItem(itemIndex, itemOffset)
                }
            }
    }

    LaunchedEffect(tabListState, pagerState) {
        var lastCenteredTab = restoredTab
        snapshotFlow { tabListState.centeredTabIndex(tabs.size) }
            .collect { centeredTab ->
                if (tabListState.isScrollInProgress && centeredTab != lastCenteredTab) {
                    lastCenteredTab = centeredTab
                    onTabSelected(centeredTab)
                    pagerState.scrollToPage(centeredTab)
                }
            }
    }

    Column(modifier = modifier) {
        AnimatedContent(
            targetState = anyEditMode,
            transitionSpec = { fadeIn(animationSpec = tween(180)) togetherWith fadeOut(animationSpec = tween(140)) },
            label = "home-top-bar",
        ) { editing ->
            if (editing) {
                Row(
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextButton(
                        onClick = {
                            if (playlistEditMode) {
                                selectedPlaylistIds =
                                    if (editAllSelected) {
                                        emptyList()
                                    } else {
                                        customPlaylists.map { it.id }
                                    }
                            } else {
                                contentEditSelectAllRequest += 1
                            }
                        },
                    ) {
                        Icon(
                            if (editAllSelected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary,
                            modifier = Modifier.padding(end = 8.dp),
                        )
                    }
                    Text(
                        text =
                            if (editSelectedCount > 0) {
                                stringResource(R.string.selected_count_plain, editSelectedCount)
                            } else {
                                stringResource(if (playlistEditMode) R.string.select_playlist else R.string.select_track)
                            },
                        color = MaterialTheme.colorScheme.primary,
                        fontSize = 18.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                }
            } else {
                Row(
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(start = 20.dp, top = 18.dp, end = 8.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Music",
                        style = MaterialTheme.typography.headlineMedium,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.weight(1f),
                    )
                    if (!youtubeMusicEnabled) {
                        IconButton(onClick = onSearch) {
                            Icon(
                                Icons.Default.Search,
                                contentDescription = stringResource(R.string.search),
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                    }
                    Box {
                        IconButton(onClick = { menuExpanded = true }) {
                            Icon(
                                Icons.Default.MoreVert,
                                contentDescription = stringResource(R.string.menu),
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                        BouncyDropdownMenu(
                            expanded = menuExpanded,
                            onDismissRequest = { menuExpanded = false },
                        ) {
                            if (isPlaylistTab) {
                                BouncyDropdownMenuItem(
                                    text = { Text(stringResource(R.string.edit)) },
                                    leadingIcon = { Icon(Icons.Default.Edit, contentDescription = null) },
                                    onClick = {
                                        menuExpanded = false
                                        if (customPlaylists.isEmpty()) {
                                            Toast
                                                .makeText(context, R.string.no_custom_playlists_found, Toast.LENGTH_SHORT)
                                                .show()
                                        } else {
                                            playlistEditMode = true
                                        }
                                    },
                                )
                            } else if (tabs[pagerState.currentPage] != HomeTab.Folder || !isTreeMode) {
                                BouncyDropdownMenuItem(
                                    text = { Text(stringResource(R.string.edit)) },
                                    leadingIcon = { Icon(Icons.Default.Edit, contentDescription = null) },
                                    onClick = {
                                        menuExpanded = false
                                        contentEditStartTab = tabs[pagerState.currentPage]
                                        contentEditStartRequest += 1
                                    },
                                )
                            }
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.settings)) },
                                onClick = {
                                    menuExpanded = false
                                    onSettings()
                                },
                            )
                        }
                    }
                }
            }
        }

        CenteredHomeTabs(
            tabs = tabs,
            pagerState = pagerState,
            listState = tabListState,
            enabled = !anyEditMode,
            onTabClick = { index ->
                onTabSelected(index)
                coroutineScope.launch { pagerState.animateScrollToPage(index) }
            },
        )

        when {
            !library.permissionGranted && library.tracks.isEmpty() -> {
                PermissionState(onRequestPermission)
            }

            library.loading -> {
                LoadingState()
            }

            library.error != null -> {
                EmptyPanel(library.error)
            }

            else -> {
                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.fillMaxSize().padding(bottom = if (youtubeMusicEnabled) 84.dp else 0.dp),
                    userScrollEnabled = !anyEditMode,
                ) { page ->
                    val pageTab = tabs[page]
                    val pageEditStartRequest =
                        if (contentEditStartTab == pageTab && pagerState.currentPage == page) {
                            contentEditStartRequest
                        } else {
                            0
                        }
                    when (pageTab) {
                        HomeTab.Favorite -> {
                            FavoriteTab(
                                library = library,
                                onTrackClick = onTrackClick,
                                currentTrackId = currentTrackId,
                                onTrackMenu = onTrackMenu,
                                onArtistClick = onArtistClick,
                                onAlbumClick = onAlbumClick,
                                onFolderClick = onFolderClick,
                                onPlaylistClick = onPlaylistClick,
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onToggleFavoriteItem = onToggleFavoriteItem,
                                onEditModeChanged = { contentEditMode = it },
                                editStartRequest = pageEditStartRequest,
                                selectAllRequest = contentEditSelectAllRequest,
                                onEditSelectionChanged = { count, allSelected ->
                                    contentEditSelectedCount = count
                                    contentEditAllSelected = allSelected
                                },
                            )
                        }

                        HomeTab.Playlist -> {
                            PlaylistTab(
                                library = library,
                                onPlaylistClick = onPlaylistClick,
                                onCreatePlaylist = onCreatePlaylist,
                                editMode = playlistEditMode,
                                selectedPlaylistIds = selectedPlaylistIds,
                                onTogglePlaylistSelection = { playlistId ->
                                    selectedPlaylistIds =
                                        if (playlistId in selectedPlaylistIds) {
                                            selectedPlaylistIds - playlistId
                                        } else {
                                            selectedPlaylistIds + playlistId
                                        }
                                },
                                onEnterEditMode = { playlistEditMode = true },
                                onExitEditMode = { playlistEditMode = false },
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onRenamePlaylist = onRenamePlaylist,
                                onDeletePlaylists = onDeletePlaylists,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onYtmPlaylistClick = { browseId -> onNavigate(MainRoute.YtmPlaylist(browseId)) },
                            )
                        }

                        HomeTab.Track -> {
                            TrackTab(
                                library = library,
                                onTrackClick = onTrackClick,
                                currentTrackId = currentTrackId,
                                onTrackMenu = onTrackMenu,
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onDeleteTracksPermanently = onDeleteTracksPermanently,
                                onEditModeChanged = { contentEditMode = it },
                                editStartRequest = pageEditStartRequest,
                                selectAllRequest = contentEditSelectAllRequest,
                                onEditSelectionChanged = { count, allSelected ->
                                    contentEditSelectedCount = count
                                    contentEditAllSelected = allSelected
                                },
                            )
                        }

                        HomeTab.Album -> {
                            AlbumTab(
                                library = library,
                                sharedTransitionScope = sharedTransitionScope,
                                animatedVisibilityScope = animatedVisibilityScope,
                                onAlbumClick = onAlbumClick,
                                currentTrackId = currentTrackId,
                                onTrackMenu = onTrackMenu,
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onDeleteTracksPermanently = onDeleteTracksPermanently,
                                onEditModeChanged = { contentEditMode = it },
                                editStartRequest = pageEditStartRequest,
                                selectAllRequest = contentEditSelectAllRequest,
                                onEditSelectionChanged = { count, allSelected ->
                                    contentEditSelectedCount = count
                                    contentEditAllSelected = allSelected
                                },
                            )
                        }

                        HomeTab.Artist -> {
                            ArtistTab(
                                library = library,
                                onArtistClick = onArtistClick,
                                currentTrackId = currentTrackId,
                                onTrackMenu = onTrackMenu,
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onDeleteTracksPermanently = onDeleteTracksPermanently,
                                onEditModeChanged = { contentEditMode = it },
                                editStartRequest = pageEditStartRequest,
                                selectAllRequest = contentEditSelectAllRequest,
                                onEditSelectionChanged = { count, allSelected ->
                                    contentEditSelectedCount = count
                                    contentEditAllSelected = allSelected
                                },
                            )
                        }

                        HomeTab.Folder -> {
                            FolderTab(
                                library = library,
                                onFolderClick = onFolderClick,
                                onTrackClick = onTrackClick,
                                currentTrackId = currentTrackId,
                                onTrackMenu = onTrackMenu,
                                onReplaceCurrentQueue = onReplaceCurrentQueue,
                                onAddTracksToRoute = onAddTracksToRoute,
                                onDeleteTracksPermanently = onDeleteTracksPermanently,
                                onEditModeChanged = { contentEditMode = it },
                                editStartRequest = pageEditStartRequest,
                                selectAllRequest = contentEditSelectAllRequest,
                                onEditSelectionChanged = { count, allSelected ->
                                    contentEditSelectedCount = count
                                    contentEditAllSelected = allSelected
                                },
                                onViewModeChanged = { isTreeMode = it },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CenteredHomeTabs(
    tabs: List<HomeTab>,
    pagerState: PagerState,
    listState: LazyListState,
    enabled: Boolean = true,
    onTabClick: (Int) -> Unit,
) {
    val pagerPosition = pagerState.currentPage + pagerState.currentPageOffsetFraction
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val horizontalPadding = ((maxWidth - HOME_TAB_WIDTH) / 2).coerceAtLeast(0.dp)
        LazyRow(
            state = listState,
            modifier = Modifier.fillMaxWidth(),
            contentPadding = PaddingValues(horizontal = horizontalPadding),
            userScrollEnabled = enabled,
        ) {
            itemsIndexed(tabs, key = { _, tab -> tab.name }) { index, tab ->
                val progress = (1f - abs(index - pagerPosition)).coerceIn(0f, 1f)
                val scale = 0.92f + (0.16f * progress)
                val color =
                    lerp(
                        MaterialTheme.colorScheme.onSurfaceVariant,
                        MaterialTheme.colorScheme.primary,
                        progress,
                    )
                Box(
                    modifier =
                        Modifier
                            .width(HOME_TAB_WIDTH)
                            .height(40.dp)
                            .clickable(enabled = enabled) { onTabClick(index) },
                    contentAlignment = Alignment.Center,
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = stringResource(tab.labelRes),
                            color = color,
                            fontSize = 14.sp,
                            letterSpacing = 0.2.sp,
                            fontWeight = if (progress >= 0.5f) FontWeight.SemiBold else FontWeight.Normal,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            textAlign = TextAlign.Center,
                            modifier =
                                Modifier.graphicsLayer {
                                    scaleX = scale
                                    scaleY = scale
                                },
                        )
                        Spacer(Modifier.height(4.dp))
                        Box(
                            modifier =
                                Modifier
                                    .width(14.dp)
                                    .height(2.dp)
                                    .alpha(progress)
                                    .clip(RoundedCornerShape(1.dp))
                                    .background(MaterialTheme.colorScheme.primary),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchScreen(
    library: LibraryState,
    onBack: () -> Unit,
    youtubeMusicEnabled: Boolean,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onShowAllTracks: (String) -> Unit,
    onShowAllArtists: (String) -> Unit,
    onShowAllAlbums: (String) -> Unit,
    onArtistClick: (ArtistGroup) -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    onNavigate: (MainRoute) -> Unit = {},
    onYtmTrackClick: (me.ayra.music.ytm.YtmSong, List<me.ayra.music.ytm.YtmSong>) -> Unit = { _, _ -> },
    modifier: Modifier = Modifier,
) {
    var query by rememberSaveable { mutableStateOf("") }
    var submittedYtmQuery by rememberSaveable { mutableStateOf("") }
    var selectedSearchTab by rememberSaveable { mutableIntStateOf(0) }
    val keyboardController = LocalSoftwareKeyboardController.current
    val normalizedQuery = query.trim()
    val trackResults =
        if (normalizedQuery.isBlank()) {
            emptyList()
        } else {
            library.tracks.filter {
                it.title.contains(normalizedQuery, ignoreCase = true) ||
                    it.artist.contains(normalizedQuery, ignoreCase = true) ||
                    it.album.contains(normalizedQuery, ignoreCase = true)
            }
        }
    val artistResults =
        if (normalizedQuery.isBlank()) {
            emptyList()
        } else {
            library.artists.filter { it.name.contains(normalizedQuery, ignoreCase = true) }
        }
    val albumResults =
        if (normalizedQuery.isBlank()) {
            emptyList()
        } else {
            library.albums.filter {
                it.title.contains(normalizedQuery, ignoreCase = true) ||
                    it.artist.contains(normalizedQuery, ignoreCase = true)
            }
        }

    Column(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            TextField(
                value = query,
                onValueChange = { query = it },
                modifier = Modifier.weight(1f),
                singleLine = true,
                textStyle =
                    MaterialTheme.typography.headlineSmall.copy(
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.Bold,
                    ),
                placeholder = {
                    Text(stringResource(R.string.search), color = MaterialTheme.colorScheme.onSurfaceVariant)
                },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions =
                    KeyboardActions(
                        onSearch = {
                            if (selectedSearchTab == 1) submittedYtmQuery = normalizedQuery
                            keyboardController?.hide()
                        },
                    ),
                colors =
                    TextFieldDefaults.colors(
                        focusedContainerColor = Color.Transparent,
                        unfocusedContainerColor = Color.Transparent,
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                    ),
            )
            IconButton(
                onClick = {
                    if (query.isBlank()) {
                        onBack()
                    } else {
                        query = ""
                        submittedYtmQuery = ""
                    }
                },
            ) {
                Icon(Icons.Default.Close, contentDescription = stringResource(R.string.close), tint = MaterialTheme.colorScheme.primary)
            }
        }

        if (youtubeMusicEnabled) {
            YtmFeature.SearchTabs(
                selectedTab = selectedSearchTab,
                onTabSelected = { selectedSearchTab = it },
            )
        }

        if (youtubeMusicEnabled && selectedSearchTab == 1) {
            YtmFeature.YtmSearchScreen(
                query = submittedYtmQuery,
                suggestionInput = normalizedQuery,
                onSuggestionSelected = { suggestion ->
                    query = suggestion
                    submittedYtmQuery = suggestion
                    keyboardController?.hide()
                },
                onNavigate = onNavigate,
                onTrackClick = onYtmTrackClick,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 20.dp, top = 12.dp, end = 20.dp, bottom = 116.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                if (normalizedQuery.isBlank()) {
                    item { EmptyInline(stringResource(R.string.search_hint)) }
                } else {
                    item { SectionTitle("Track (${trackResults.size})") }
                    if (trackResults.isNotEmpty()) {
                        item {
                            SearchPanel {
                                trackResults.take(4).forEachIndexed { index, track ->
                                    TrackRow(
                                        track = track,
                                        onClick = { onTrackClick(track, trackResults) },
                                        currentTrackId = currentTrackId,
                                        onMenuClick = { onTrackMenu(track) },
                                    )
                                    if (index != trackResults.take(4).lastIndex) SearchDivider()
                                }
                                if (trackResults.size > 4) {
                                    SearchDivider()
                                    Text(
                                        stringResource(R.string.show_all),
                                        modifier =
                                            Modifier
                                                .fillMaxWidth()
                                                .clickable { onShowAllTracks(normalizedQuery) }
                                                .padding(vertical = 12.dp),
                                        textAlign = TextAlign.Center,
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            }
                        }
                    } else {
                        item { SearchEmpty(stringResource(R.string.no_tracks_found)) }
                    }

                    item { SectionTitle("Artist (${artistResults.size})") }
                    if (artistResults.isNotEmpty()) {
                        item {
                            SearchPanel {
                                artistResults.take(4).forEachIndexed { index, artist ->
                                    MediaGroupRow(
                                        artwork = artist.tracks.firstOrNull()?.albumArtUri,
                                        title = artist.name,
                                        subtitle = "${artist.albums} albums ${artist.tracks.size} tracks",
                                        onClick = { onArtistClick(artist) },
                                    )
                                    if (index != artistResults.take(4).lastIndex) SearchDivider()
                                }
                                if (artistResults.size > 4) {
                                    SearchDivider()
                                    Text(
                                        stringResource(R.string.show_all),
                                        modifier =
                                            Modifier
                                                .fillMaxWidth()
                                                .clickable { onShowAllArtists(normalizedQuery) }
                                                .padding(vertical = 12.dp),
                                        textAlign = TextAlign.Center,
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            }
                        }
                    } else {
                        item { SearchEmpty(stringResource(R.string.no_artists_found)) }
                    }

                    item { SectionTitle("Album (${albumResults.size})") }
                    if (albumResults.isNotEmpty()) {
                        item {
                            SearchPanel {
                                albumResults.take(4).forEachIndexed { index, album ->
                                    MediaGroupRow(
                                        artwork = album.tracks.firstOrNull()?.albumArtUri,
                                        title = album.title,
                                        subtitle = album.artist,
                                        onClick = { onAlbumClick(album) },
                                    )
                                    if (index != albumResults.take(4).lastIndex) SearchDivider()
                                }
                                if (albumResults.size > 4) {
                                    SearchDivider()
                                    Text(
                                        stringResource(R.string.show_all),
                                        modifier =
                                            Modifier
                                                .fillMaxWidth()
                                                .clickable { onShowAllAlbums(normalizedQuery) }
                                                .padding(vertical = 12.dp),
                                        textAlign = TextAlign.Center,
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            }
                        }
                    } else {
                        item { SearchEmpty(stringResource(R.string.no_albums_found)) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchPillTab(
    selected: Boolean,
    text: String,
    onClick: () -> Unit,
) {
    Surface(
        modifier = Modifier.clip(CircleShape).clickable(onClick = onClick),
        shape = CircleShape,
        color = if (selected) MaterialTheme.colorScheme.secondaryContainer else Color.Transparent,
    ) {
        Text(
            text = text,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            style = MaterialTheme.typography.labelLarge,
            color = if (selected) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun SearchTrackResultsScreen(
    query: String,
    library: LibraryState,
    onBack: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    modifier: Modifier = Modifier,
) {
    val normalizedQuery = query.trim()
    val trackResults =
        remember(normalizedQuery, library.tracks) {
            if (normalizedQuery.isBlank()) {
                emptyList()
            } else {
                library.tracks.filter {
                    it.title.contains(normalizedQuery, ignoreCase = true) ||
                        it.artist.contains(normalizedQuery, ignoreCase = true) ||
                        it.album.contains(normalizedQuery, ignoreCase = true)
                }
            }
        }

    Column(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 8.dp, top = 18.dp, end = 12.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = stringResource(R.string.search_results),
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = "$normalizedQuery | ${trackResults.size}",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        RoundedPanelList(listState = rememberLazyListState(), topPadding = 0.dp) {
            item {
                DetailSortHeader(
                    label = stringResource(R.string.tracks_count, trackResults.size),
                    onPlay = {
                        trackResults.firstOrNull()?.let {
                            onTrackClick(it, trackResults)
                        }
                    },
                    onShuffle = {
                        val shuffled = trackResults.shuffled()
                        shuffled.firstOrNull()?.let {
                            onTrackClick(it, shuffled)
                        }
                    },
                )
            }
            items(trackResults, key = { it.id }) { track ->
                TrackRow(
                    track = track,
                    onClick = { onTrackClick(track, trackResults) },
                    currentTrackId = currentTrackId,
                    onMenuClick = { onTrackMenu(track) },
                    modifier = Modifier.animateItem(),
                )
            }
            if (trackResults.isEmpty()) {
                item { EmptyInline(stringResource(R.string.no_tracks_found)) }
            }
        }
    }
}

@Composable
private fun SearchArtistResultsScreen(
    query: String,
    library: LibraryState,
    onBack: () -> Unit,
    onArtistClick: (ArtistGroup) -> Unit,
    modifier: Modifier = Modifier,
) {
    val normalizedQuery = query.trim()
    val artistResults =
        remember(normalizedQuery, library.artists) {
            if (normalizedQuery.isBlank()) {
                emptyList()
            } else {
                library.artists.filter { it.name.contains(normalizedQuery, ignoreCase = true) }
            }
        }

    SearchGroupResultsScreen(
        title = stringResource(R.string.search_results),
        subtitle = "$normalizedQuery | ${artistResults.size}",
        onBack = onBack,
        modifier = modifier,
    ) {
        item { SortHeader(stringResource(R.string.artists_count, artistResults.size)) }
        itemsIndexed(artistResults, key = { _, artist -> artist.name }) { index, artist ->
            MediaGroupRow(
                artwork = artist.tracks.firstOrNull()?.albumArtUri,
                title = artist.name,
                subtitle = "${artist.albums} albums ${artist.tracks.size} tracks",
                onClick = { onArtistClick(artist) },
                modifier = Modifier.animateItem(),
            )
            if (index != artistResults.lastIndex) SearchDivider()
        }
        if (artistResults.isEmpty()) {
            item { EmptyInline(stringResource(R.string.no_artists_found)) }
        }
    }
}

@Composable
private fun SearchAlbumResultsScreen(
    query: String,
    library: LibraryState,
    onBack: () -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    modifier: Modifier = Modifier,
) {
    val normalizedQuery = query.trim()
    val albumResults =
        remember(normalizedQuery, library.albums) {
            if (normalizedQuery.isBlank()) {
                emptyList()
            } else {
                library.albums.filter {
                    it.title.contains(normalizedQuery, ignoreCase = true) ||
                        it.artist.contains(normalizedQuery, ignoreCase = true)
                }
            }
        }

    SearchGroupResultsScreen(
        title = stringResource(R.string.search_results),
        subtitle = "$normalizedQuery | ${albumResults.size}",
        onBack = onBack,
        modifier = modifier,
    ) {
        item { SortHeader(stringResource(R.string.albums_count, albumResults.size)) }
        itemsIndexed(albumResults, key = { _, album -> album.id }) { index, album ->
            MediaGroupRow(
                artwork = album.tracks.firstOrNull()?.albumArtUri,
                title = album.title,
                subtitle = album.artist,
                onClick = { onAlbumClick(album) },
                modifier = Modifier.animateItem(),
            )
            if (index != albumResults.lastIndex) SearchDivider()
        }
        if (albumResults.isEmpty()) {
            item { EmptyInline(stringResource(R.string.no_albums_found)) }
        }
    }
}

@Composable
private fun SearchGroupResultsScreen(
    title: String,
    subtitle: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    Column(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 8.dp, top = 18.dp, end = 12.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        RoundedPanelList(listState = rememberLazyListState(), topPadding = 0.dp, content = content)
    }
}

@Composable
private fun PermissionState(onRequestPermission: () -> Unit) {
    OutlinedCard(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(20.dp),
        shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp, bottomStart = 24.dp, bottomEnd = 24.dp),
        colors = CardDefaults.outlinedCardColors(containerColor = tabContentContainerColor()),
    ) {
        Column(
            modifier = Modifier.padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(
                Icons.Default.LibraryMusic,
                contentDescription = null,
                modifier = Modifier.size(38.dp),
                tint = MaterialTheme.colorScheme.primary,
            )
            Text(stringResource(R.string.allow_music_access), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.allow_music_access_subtitle), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Button(onClick = onRequestPermission) {
                Text(stringResource(R.string.grant_permission))
            }
        }
    }
}

@Composable
private fun LoadingState() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
        Text(stringResource(R.string.scanning), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun tabContentContainerColor(): Color =
    MaterialTheme.colorScheme.surfaceContainer.copy(
        alpha = if (LocalFancyTabContentBackground.current) FANCY_TAB_CONTENT_ALPHA else 1f,
    )

@Composable
private fun appBackgroundContainerColor(): Color =
    MaterialTheme.colorScheme.background.copy(
        alpha = if (LocalFancyTabContentBackground.current) FANCY_TAB_CONTENT_ALPHA_TRANSPARENT else 1f,
    )

@Composable
private fun rememberHomeLazyListState(): LazyListState = rememberSaveable(saver = LazyListState.Saver) { LazyListState() }

@Composable
private fun rememberHomeLazyGridState(): LazyGridState = rememberSaveable(saver = LazyGridState.Saver) { LazyGridState() }

@Composable
private fun FavoriteTab(
    library: LibraryState,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onArtistClick: (ArtistGroup) -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    onFolderClick: (FolderGroup) -> Unit,
    onPlaylistClick: (PlaylistGroup) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onToggleFavoriteItem: (String, String) -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    editStartRequest: Int,
    selectAllRequest: Int,
    onEditSelectionChanged: (Int, Boolean) -> Unit,
) {
    val context = LocalContext.current
    val gridState = rememberHomeLazyGridState()
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedKeys by rememberSaveable { mutableStateOf(emptyList<String>()) }
    val favoriteCards =
        remember(library.favoriteItems, library.favoriteTracks, library.artists, library.albums, library.folders, library.playlists) {
            library.favoriteCards()
        }
    val selectedCards =
        remember(favoriteCards, selectedKeys) {
            val selected = selectedKeys.toSet()
            favoriteCards.filter { it.selectionKey in selected }
        }
    val selectedTracks = remember(selectedCards) { selectedCards.flatMap { it.tracks }.distinctBy { it.id } }
    val canDeleteFavorites = selectedCards.any { it.type != FavoriteType.Track }
    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedKeys = emptyList()
    }
    LaunchedEffect(editStartRequest) {
        if (editStartRequest > 0 && favoriteCards.isNotEmpty()) editMode = true
    }
    LaunchedEffect(editMode, selectedKeys, favoriteCards) {
        onEditSelectionChanged(
            if (editMode) selectedKeys.size else 0,
            editMode && favoriteCards.isNotEmpty() && selectedKeys.size == favoriteCards.size,
        )
    }
    LaunchedEffect(selectAllRequest) {
        if (editMode && selectAllRequest > 0) {
            selectedKeys =
                if (selectedKeys.size == favoriteCards.size) {
                    emptyList()
                } else {
                    favoriteCards.map { it.selectionKey }
                }
        }
    }
    BackHandler(enabled = editMode) {
        editMode = false
    }
    if (favoriteCards.isEmpty()) {
        EmptyPanel(stringResource(R.string.favorite_empty))
        return
    }
    Box(modifier = Modifier.fillMaxSize()) {
        LazyVerticalGrid(
            state = gridState,
            columns = GridCells.Fixed(2),
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(top = 14.dp)
                    .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                    .background(tabContentContainerColor()),
            contentPadding = PaddingValues(start = 20.dp, top = 18.dp, end = 20.dp, bottom = if (editMode) 128.dp else 116.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            item(span = { GridItemSpan(maxLineSpan) }) { SortHeader(stringResource(R.string.sort_favorite_date)) }
            items(favoriteCards, key = { it.selectionKey }) { card ->
                FavoriteGridCard(
                    card = card,
                    selectionVisible = editMode,
                    selected = card.selectionKey in selectedKeys,
                    modifier =
                        Modifier
                            .animateItem()
                            .combinedClickable(
                                onClick = {
                                    if (editMode) {
                                        selectedKeys =
                                            if (card.selectionKey in
                                                selectedKeys
                                            ) {
                                                selectedKeys - card.selectionKey
                                            } else {
                                                selectedKeys + card.selectionKey
                                            }
                                    } else {
                                        when (card.type) {
                                            FavoriteType.Track -> card.playlist?.let(onPlaylistClick)
                                            FavoriteType.Artist -> card.artist?.let(onArtistClick)
                                            FavoriteType.Folder -> card.folder?.let(onFolderClick)
                                            FavoriteType.Album -> card.album?.let(onAlbumClick)
                                            FavoriteType.Playlist -> card.playlist?.let(onPlaylistClick)
                                        }
                                    }
                                },
                                onLongClick = {
                                    editMode = true
                                    selectedKeys = listOf(card.selectionKey)
                                },
                            ),
                )
            }
        }
        AnimatedVisibility(
            visible = editMode,
            modifier = Modifier.align(Alignment.BottomCenter),
            enter = slideInVertically(animationSpec = tween(220)) { it } + fadeIn(animationSpec = tween(180)),
            exit = slideOutVertically(animationSpec = tween(180)) { it } + fadeOut(animationSpec = tween(140)),
        ) {
            PlaylistEditBottomBar(
                hasSelection = selectedCards.isNotEmpty(),
                deleteEnabled = canDeleteFavorites,
                onPlay = {
                    if (selectedTracks.isNotEmpty()) {
                        onReplaceCurrentQueue(selectedTracks)
                        editMode = false
                    }
                },
                onAdd = {
                    if (selectedTracks.isNotEmpty()) {
                        onAddTracksToRoute(selectedTracks)
                        editMode = false
                    }
                },
                onShare = { shareTracks(context, selectedTracks) },
                onDelete = {
                    selectedCards.filterNot { it.type == FavoriteType.Track }.forEach {
                        onToggleFavoriteItem(it.type, it.key)
                    }
                    editMode = false
                },
            )
        }
    }
}

@Composable
private fun PlaylistTab(
    library: LibraryState,
    onPlaylistClick: (PlaylistGroup) -> Unit,
    onCreatePlaylist: (String) -> Unit,
    editMode: Boolean,
    selectedPlaylistIds: List<String>,
    onTogglePlaylistSelection: (String) -> Unit,
    onEnterEditMode: () -> Unit,
    onExitEditMode: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onRenamePlaylist: (String, String) -> Unit,
    onDeletePlaylists: (List<String>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    ytmLikedMusic: me.ayra.music.ytm.YtmPlaylist? = null,
    onYtmPlaylistClick: (String) -> Unit = {},
) {
    val context = LocalContext.current
    val isYtmEnabled = remember { YtmFeature.isEnabled(context) }
    var fetchedYtmLikedMusic by remember { mutableStateOf<me.ayra.music.ytm.YtmPlaylist?>(ytmLikedMusic ?: YtmLikedMusicCache.get()) }
    val listState = rememberHomeLazyListState()
    var createDialog by rememberSaveable { mutableStateOf(false) }
    var playlistName by rememberSaveable { mutableStateOf("") }
    var renamePlaylist by remember { mutableStateOf<PlaylistGroup?>(null) }
    var renameName by rememberSaveable { mutableStateOf("") }
    val preferences = rememberSortPreferences()
    var listSort by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(SORT_PLAYLIST_LIST, PlaylistListSort.Name, PlaylistListSort.entries))
    }
    val smartPlaylists = remember(library.tracks, library.favoriteItems, library.trackStats) { library.smartPlaylists() }
    val customPlaylists =
        remember(library.playlists, library.trackStats, listSort) {
            library.playlists
                .filter { playlist -> playlist.id.startsWith(CUSTOM_PLAYLIST_PREFIX) }
                .sortedWith(library.customPlaylistComparator(listSort))
        }
    val selectedPlaylists =
        remember(customPlaylists, selectedPlaylistIds) {
            val selected = selectedPlaylistIds.toSet()
            customPlaylists.filter { it.id in selected }
        }
    val selectedTracks = remember(selectedPlaylists) { selectedPlaylists.flatMap { it.tracks }.distinctBy { it.id } }
    val focusRequester = remember { FocusRequester() }

    // Fetch YTM liked music only if not cached
    LaunchedEffect(isYtmEnabled) {
        if (isYtmEnabled && !YtmLikedMusicCache.hasAttemptedFetch() && fetchedYtmLikedMusic == null) {
            val accountRepository =
                me.ayra.music.ytm
                    .YtmAccountRepository(context)
            val hasAccount = accountRepository.getSelectedAccount() != null
            if (hasAccount) {
                val prefs = context.getSharedPreferences("ytm_prefs", android.content.Context.MODE_PRIVATE)
                val countryCode = prefs.getString("ytm_country_content", "US") ?: "US"
                val repo =
                    me.ayra.music.ytm
                        .YtmRepository(context)
                repo
                    .getLibrary(countryCode)
                    .onSuccess { result ->
                        fetchedYtmLikedMusic = result.likedMusic
                        YtmLikedMusicCache.set(result.likedMusic)
                    }.onFailure {
                        YtmLikedMusicCache.set(null)
                    }
            } else {
                YtmLikedMusicCache.set(null)
            }
        }
    }

    if (library.allTracks.isEmpty()) {
        EmptyPanel(stringResource(R.string.playlist_empty))
        return
    }
    renamePlaylist?.let { playlist ->
        AlertDialog(
            onDismissRequest = {
                renamePlaylist = null
                renameName = ""
            },
            title = { Text(stringResource(R.string.rename)) },
            text = {
                OutlinedTextField(
                    value = renameName,
                    onValueChange = { renameName = it },
                    singleLine = true,
                    label = { Text(stringResource(R.string.playlist_name)) },
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    enabled = renameName.isNotBlank(),
                    onClick = {
                        val name = renameName.trim()
                        if (name.isNotEmpty()) {
                            onRenamePlaylist(playlist.id, name)
                            renamePlaylist = null
                            renameName = ""
                        }
                    },
                ) { Text(stringResource(R.string.done)) }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        renamePlaylist = null
                        renameName = ""
                    },
                ) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    if (createDialog) {
        LaunchedEffect(Unit) {
            focusRequester.requestFocus()
        }

        AlertDialog(
            onDismissRequest = { createDialog = false },
            title = {
                Text(stringResource(R.string.create_playlist))
            },
            text = {
                OutlinedTextField(
                    value = playlistName,
                    onValueChange = {
                        if (it.length <= 64) {
                            playlistName = it
                        }
                    },
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .focusRequester(focusRequester),
                    singleLine = true,
                    shape = RoundedCornerShape(16.dp),
                    label = {
                        Text(stringResource(R.string.playlist_name))
                    },
                    placeholder = {
                        Text("My Playlist")
                    },
                    leadingIcon = {
                        Icon(
                            Icons.Rounded.QueueMusic,
                            contentDescription = null,
                        )
                    },
                    supportingText = {
                        Text("${playlistName.length}/64")
                    },
                    keyboardOptions =
                        KeyboardOptions(
                            capitalization = KeyboardCapitalization.Words,
                            imeAction = ImeAction.Done,
                        ),
                    keyboardActions =
                        KeyboardActions(
                            onDone = {
                                val name = playlistName.trim()
                                if (name.isNotEmpty()) {
                                    createDialog = false
                                    playlistName = ""
                                    onCreatePlaylist(name)
                                }
                            },
                        ),
                )
            },
            confirmButton = {
                TextButton(
                    enabled = playlistName.isNotBlank(),
                    onClick = {
                        val name = playlistName.trim()
                        if (name.isNotEmpty()) {
                            createDialog = false
                            playlistName = ""
                            onCreatePlaylist(name)
                        }
                    },
                ) {
                    Text(stringResource(R.string.next))
                }
            },
            dismissButton = {
                TextButton(
                    onClick = { createDialog = false },
                ) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    Box(modifier = Modifier.fillMaxSize()) {
        LazyColumn(
            state = listState,
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(top = 14.dp)
                    .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                    .background(tabContentContainerColor()),
            contentPadding = PaddingValues(start = 20.dp, top = 18.dp, end = 20.dp, bottom = if (editMode) 112.dp else 116.dp),
        ) {
            if (!editMode) {
                item {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        SortHeader(
                            label = stringResource(listSort.labelRes),
                            modifier = Modifier.weight(1f),
                            options = PlaylistListSort.entries.map { stringResource(it.labelRes) },
                            onOptionSelected = { label ->
                                PlaylistListSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let {
                                    listSort = it
                                    preferences.saveSort(SORT_PLAYLIST_LIST, it.name)
                                }
                            },
                        )
                        IconButton(onClick = { createDialog = true }) {
                            Icon(
                                Icons.Default.Add,
                                contentDescription = stringResource(R.string.create_playlist),
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                    }
                }
                item {
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        items(smartPlaylists, key = { it.title }) { playlist ->
                            ArtworkCard(
                                title = playlist.title,
                                subtitle = "${playlist.tracks.size} tracks",
                                artwork = playlist.artwork,
                                modifier =
                                    Modifier
                                        .width(150.dp)
                                        .clickable { onPlaylistClick(playlist) },
                            )
                        }
                    }
                }
                if (fetchedYtmLikedMusic != null) {
                    item {
                        Column {
                            Row(
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .clickable { onYtmPlaylistClick(fetchedYtmLikedMusic!!.browseId ?: fetchedYtmLikedMusic!!.id) }
                                        .padding(vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                AlbumArt(
                                    fetchedYtmLikedMusic!!.thumbnailUrl?.let { android.net.Uri.parse(it) },
                                    Modifier.size(56.dp),
                                    RoundedCornerShape(13.dp),
                                )
                                Column(
                                    modifier =
                                        Modifier
                                            .weight(1f)
                                            .padding(start = 14.dp),
                                ) {
                                    Text(
                                        stringResource(R.string.youtube_favorites),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        fontSize = 19.sp,
                                    )
                                    Text(
                                        fetchedYtmLikedMusic!!.title,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 14.sp,
                                    )
                                }
                            }
                            HorizontalDivider(
                                modifier = Modifier.padding(start = 68.dp),
                                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
                            )
                        }
                    }
                }
            }
            if (customPlaylists.isEmpty()) {
                item { EmptyInline(stringResource(R.string.no_custom_playlists_found)) }
            } else {
                itemsIndexed(customPlaylists, key = { _, playlist -> playlist.id }) { index, playlist ->
                    if (editMode) {
                        EditablePlaylistRowWithDivider(
                            playlist = playlist,
                            selected = playlist.id in selectedPlaylistIds,
                            showDivider = index != customPlaylists.lastIndex,
                            onToggle = { onTogglePlaylistSelection(playlist.id) },
                            modifier = Modifier.animateItem(),
                        )
                    } else {
                        PlaylistRowWithDivider(
                            playlist = playlist,
                            showDivider = index != customPlaylists.lastIndex,
                            onClick = { onPlaylistClick(playlist) },
                            onLongClick = {
                                onTogglePlaylistSelection(playlist.id)
                                onEnterEditMode()
                            },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
        AnimatedVisibility(
            visible = editMode,
            modifier = Modifier.align(Alignment.BottomCenter),
            enter = slideInVertically(animationSpec = tween(220)) { it } + fadeIn(animationSpec = tween(180)),
            exit = slideOutVertically(animationSpec = tween(180)) { it } + fadeOut(animationSpec = tween(140)),
        ) {
            PlaylistEditBottomBar(
                hasSelection = selectedPlaylists.isNotEmpty(),
                showRename = true,
                renameEnabled = selectedPlaylists.size == 1,
                onPlay = {
                    if (selectedTracks.isNotEmpty()) {
                        onReplaceCurrentQueue(selectedTracks)
                        onExitEditMode()
                    }
                },
                onAdd = {
                    if (selectedTracks.isNotEmpty()) {
                        onAddTracksToRoute(selectedTracks)
                        onExitEditMode()
                    }
                },
                onShare = {
                    val intent =
                        Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                            type = "audio/*"
                            putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(selectedTracks.map { it.uri }))
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                    context.startActivity(Intent.createChooser(intent, null))
                },
                onDelete = {
                    onDeletePlaylists(selectedPlaylistIds)
                    onExitEditMode()
                },
                onRename = {
                    selectedPlaylists.singleOrNull()?.let {
                        renameName = it.title
                        renamePlaylist = it
                    }
                },
            )
        }
    }
}

@Composable
private fun PlaylistDetailScreen(
    playlist: PlaylistGroup,
    onBack: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    isFavorite: Boolean,
    onToggleFavorite: () -> Unit,
    onAddTracks: () -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onReplacePlaylistTracks: (List<Track>) -> Unit,
    onRenamePlaylist: (String) -> Unit,
    onSettings: () -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val listState = rememberLazyListState()
    val preferences = rememberSortPreferences()
    var menuExpanded by remember { mutableStateOf(false) }
    var renameDialog by rememberSaveable(playlist.id) { mutableStateOf(false) }
    var renameName by rememberSaveable(playlist.id) { mutableStateOf(playlist.title) }
    var editMode by rememberSaveable(playlist.id) { mutableStateOf(false) }
    var selectedIds by rememberSaveable(playlist.id) { mutableStateOf(emptyList<Long>()) }
    var editTracks by remember(playlist.id) { mutableStateOf(playlist.tracks) }
    var sort by rememberSaveable(playlist.id) {
        mutableStateOf(preferences.loadEnumSort(SORT_PLAYLIST_PREFIX + playlist.id, PlaylistSort.CustomOrder, PlaylistSort.entries))
    }
    LaunchedEffect(playlist.tracks) {
        if (!editMode) editTracks = playlist.tracks
    }
    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedIds = emptyList()
    }
    BackHandler(enabled = editMode) {
        editMode = false
    }
    if (renameDialog) {
        AlertDialog(
            onDismissRequest = {
                renameDialog = false
                renameName = playlist.title
            },
            title = { Text(stringResource(R.string.rename)) },
            text = {
                OutlinedTextField(
                    value = renameName,
                    onValueChange = { renameName = it },
                    singleLine = true,
                    label = { Text(stringResource(R.string.playlist_name)) },
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    enabled = renameName.isNotBlank(),
                    onClick = {
                        val name = renameName.trim()
                        if (name.isNotEmpty()) {
                            onRenamePlaylist(name)
                            renameDialog = false
                        }
                    },
                ) { Text(stringResource(R.string.done)) }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        renameDialog = false
                        renameName = playlist.title
                    },
                ) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    val tracks =
        remember(playlist.tracks, editTracks, editMode, sort) {
            val source = if (editMode) editTracks else playlist.tracks
            when {
                editMode -> {
                    source
                }

                sort == PlaylistSort.CustomOrder -> {
                    source
                }

                sort == PlaylistSort.Name -> {
                    source.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.title })
                }

                else -> {
                    source.sortedWith(
                        compareBy<Track, String>(String.CASE_INSENSITIVE_ORDER) { it.artist }
                            .thenBy(String.CASE_INSENSITIVE_ORDER) { it.title },
                    )
                }
            }
        }
    val selectedSet = remember(selectedIds) { selectedIds.toSet() }
    val selectedTracks = remember(selectedSet, editTracks) { editTracks.filter { it.id in selectedSet } }
    val isCustomPlaylist = playlist.id.startsWith(CUSTOM_PLAYLIST_PREFIX)
    val reorderableLazyListState =
        rememberReorderableLazyListState(listState) { from, to ->
            val headerItems = if (editMode) 1 else 2
            val fromIndex = from.index - headerItems
            val toIndex = to.index - headerItems
            if (fromIndex in editTracks.indices && toIndex in editTracks.indices && fromIndex != toIndex) {
                editTracks = editTracks.toMutableList().apply { add(toIndex, removeAt(fromIndex)) }
                onReplacePlaylistTracks(editTracks)
            }
        }
    val headerHazeState = rememberHazeState()
    val showPinnedTitle by remember {
        derivedStateOf {
            listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 180
        }
    }
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 180f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "playlist-header-haze",
    )

    Box(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(top = 72.dp, bottom = if (editMode) 104.dp else MINI_PLAYER_RESERVED_BOTTOM),
        ) {
            if (!editMode) {
                item {
                    Column(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 28.dp, vertical = 8.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        AlbumArt(
                            playlist.artwork,
                            Modifier
                                .fillMaxWidth(0.34f)
                                .aspectRatio(1f),
                            RoundedCornerShape(22.dp),
                        )
                        Text(
                            text = playlist.title,
                            modifier = Modifier.padding(top = 20.dp),
                            color = MaterialTheme.colorScheme.primary,
                            fontSize = 25.sp,
                            lineHeight = 31.sp,
                            fontWeight = FontWeight.Medium,
                            textAlign = TextAlign.Center,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = stringResource(R.string.tracks_count, tracks.size),
                            modifier = Modifier.padding(top = 8.dp, bottom = 22.dp),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 15.sp,
                        )
                    }
                }
            }
            item {
                Surface(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                    color = tabContentContainerColor(),
                ) {
                    Column(
                        modifier = Modifier.padding(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 8.dp),
                    ) {
                        if (!editMode) {
                            SortHeader(
                                label = stringResource(sort.labelRes),
                                options = PlaylistSort.entries.map { stringResource(it.labelRes) },
                                onOptionSelected = { label ->
                                    PlaylistSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let {
                                        sort = it
                                        preferences.saveSort(SORT_PLAYLIST_PREFIX + playlist.id, it.name)
                                    }
                                },
                            )
                        }
                        if (tracks.isEmpty()) {
                            EmptyInline(stringResource(R.string.no_tracks_found))
                        }
                    }
                }
            }
            itemsIndexed(tracks, key = { _, track -> track.id }) { index, track ->
                if (editMode) {
                    ReorderableItem(reorderableLazyListState, key = track.id) { isDragging ->
                        Surface(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .animateItem(),
                            shape =
                                if (index == tracks.lastIndex) {
                                    RoundedCornerShape(bottomStart = 28.dp, bottomEnd = 28.dp)
                                } else {
                                    RoundedCornerShape(0.dp)
                                },
                            color = tabContentContainerColor(),
                            tonalElevation = if (isDragging) 6.dp else 0.dp,
                        ) {
                            val reorderScope = this
                            EditablePlaylistTrackRow(
                                track = track,
                                selected = track.id in selectedSet,
                                showDivider = index != tracks.lastIndex,
                                onToggle = {
                                    selectedIds = if (track.id in selectedSet) selectedIds - track.id else selectedIds + track.id
                                },
                                dragHandleModifier = with(reorderScope) { Modifier.draggableHandle() },
                                modifier =
                                    Modifier
                                        .padding(horizontal = 20.dp)
                                        .padding(bottom = if (index == tracks.lastIndex) 14.dp else 0.dp),
                            )
                        }
                    }
                } else {
                    Surface(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .animateItem(),
                        shape =
                            if (index == tracks.lastIndex) {
                                RoundedCornerShape(bottomStart = 28.dp, bottomEnd = 28.dp)
                            } else {
                                RoundedCornerShape(0.dp)
                            },
                        color = tabContentContainerColor(),
                    ) {
                        PlaylistTrackRow(
                            track = track,
                            showDivider = index != tracks.lastIndex,
                            onClick = { onTrackClick(track, tracks) },
                            currentTrackId = currentTrackId,
                            onMenuClick = { onTrackMenu(track) },
                            onLongClick =
                                if (isCustomPlaylist) {
                                    {
                                        editTracks = playlist.tracks
                                        selectedIds = listOf(track.id)
                                        editMode = true
                                    }
                                } else {
                                    null
                                },
                            modifier =
                                Modifier
                                    .padding(horizontal = 20.dp)
                                    .padding(bottom = if (index == tracks.lastIndex) 14.dp else 0.dp),
                        )
                    }
                }
            }
        }

        Row(
            modifier =
                Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxWidth()
                    .hazeEffect(state = headerHazeState, style = navigationHazeStyle(headerHazeProgress))
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = { if (editMode) editMode = false else onBack() }) {
                Icon(
                    Icons.AutoMirrored.Default.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            Text(
                text =
                    if (editMode) {
                        if (selectedIds.isNotEmpty()) {
                            stringResource(R.string.selected_count_plain, selectedIds.size)
                        } else {
                            stringResource(R.string.select_track)
                        }
                    } else {
                        playlist.title
                    },
                color = MaterialTheme.colorScheme.primary,
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier =
                    Modifier
                        .weight(1f)
                        .alpha(if (editMode || showPinnedTitle) 1f else 0f),
            )
            if (editMode) {
                TextButton(
                    onClick = {
                        selectedIds = if (selectedIds.size == editTracks.size) emptyList() else editTracks.map { it.id }
                    },
                ) {
                    val allSelected = selectedIds.size == editTracks.size
                    Icon(
                        if (allSelected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(end = 8.dp),
                    )
                }
            } else {
                IconButton(onClick = onToggleFavorite) {
                    Icon(
                        if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                        contentDescription = stringResource(R.string.favorite_playlist),
                        tint = MaterialTheme.colorScheme.primary,
                    )
                }
            }
            if (!editMode) {
                IconButton(onClick = onAddTracks) {
                    Icon(
                        Icons.Default.Add,
                        contentDescription = stringResource(R.string.add_tracks),
                        tint = MaterialTheme.colorScheme.primary,
                    )
                }
            }
            if (!editMode) {
                Box {
                    IconButton(onClick = { menuExpanded = true }) {
                        Icon(
                            Icons.Default.MoreVert,
                            contentDescription = stringResource(R.string.playlist_menu),
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
                    BouncyDropdownMenu(expanded = menuExpanded, onDismissRequest = { menuExpanded = false }) {
                        BouncyDropdownMenuItem(
                            text = { Text(stringResource(R.string.edit)) },
                            leadingIcon = { Icon(Icons.Default.Edit, contentDescription = null) },
                            enabled = isCustomPlaylist,
                            onClick = {
                                menuExpanded = false
                                editMode = true
                                editTracks = playlist.tracks
                            },
                        )
                        BouncyDropdownMenuItem(
                            text = { Text(stringResource(R.string.rename)) },
                            enabled = isCustomPlaylist,
                            onClick = {
                                menuExpanded = false
                                renameName = playlist.title
                                renameDialog = true
                            },
                        )
                        BouncyDropdownMenuItem(
                            text = { Text(stringResource(R.string.settings)) },
                            onClick = {
                                menuExpanded = false
                                onSettings()
                            },
                        )
                    }
                }
            }
        }
        AnimatedVisibility(
            visible = editMode,
            modifier = Modifier.align(Alignment.BottomCenter),
            enter = slideInVertically(animationSpec = tween(220)) { it } + fadeIn(animationSpec = tween(180)),
            exit = slideOutVertically(animationSpec = tween(180)) { it } + fadeOut(animationSpec = tween(140)),
        ) {
            PlaylistEditBottomBar(
                hasSelection = selectedTracks.isNotEmpty(),
                onPlay = {
                    onReplaceCurrentQueue(selectedTracks)
                    editMode = false
                },
                onAdd = {
                    editMode = false
                    onAddTracksToRoute(selectedTracks)
                },
                onShare = {
                    val intent =
                        Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                            type = "audio/*"
                            putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(selectedTracks.map { it.uri }))
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                    context.startActivity(Intent.createChooser(intent, null))
                },
                onDelete = {
                    editTracks = editTracks.filterNot { it.id in selectedSet }
                    selectedIds = emptyList()
                    onReplacePlaylistTracks(editTracks)
                },
            )
        }
    }
}

@Composable
private fun SelectTrackScreen(
    title: String,
    tracks: List<Track>,
    onBack: () -> Unit,
    onDone: (List<Track>) -> Unit,
    modifier: Modifier = Modifier,
) {
    var selectedIds by rememberSaveable { mutableStateOf(emptyList<Long>()) }
    var selectedTab by rememberSaveable { mutableStateOf(SelectPickerTab.Track) }
    var detailRoute by rememberSaveable { mutableStateOf<String?>(null) }
    val selectedIdSet = remember(selectedIds) { selectedIds.toSet() }
    val selectedTracks = remember(selectedIdSet, tracks) { tracks.filter { it.id in selectedIdSet } }
    val albums =
        remember(tracks) {
            tracks
                .groupBy { it.albumId }
                .map { (_, items) -> AlbumGroup(items.first().albumId, items.first().album, items.first().artist, items) }
                .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.title })
        }
    val artists =
        remember(tracks) {
            tracks
                .groupBy { it.artist.ifBlank { "Unknown artist" } }
                .map { (name, items) -> ArtistGroup(name, items.map { it.albumId }.distinct().size, items) }
                .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        }
    val folders =
        remember(tracks) {
            tracks
                .groupBy { it.folder.ifBlank { "Unknown folder" } }
                .map { (path, items) -> FolderGroup(path.substringAfterLast('/').ifBlank { path }, path, items) }
                .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        }
    val detailTracks =
        remember(detailRoute, albums, artists, folders) {
            when {
                detailRoute?.startsWith("album:") == true -> {
                    val albumId = detailRoute?.removePrefix("album:")?.toLongOrNull()
                    albums.firstOrNull { it.id == albumId }?.tracks.orEmpty()
                }

                detailRoute?.startsWith("artist:") == true -> {
                    val name = detailRoute?.removePrefix("artist:").orEmpty()
                    artists.firstOrNull { it.name == name }?.tracks.orEmpty()
                }

                detailRoute?.startsWith("folder:") == true -> {
                    val path = detailRoute?.removePrefix("folder:").orEmpty()
                    folders.firstOrNull { it.path == path }?.tracks.orEmpty()
                }

                else -> {
                    emptyList()
                }
            }
        }
    val detailTitle =
        when {
            detailRoute?.startsWith("album:") == true -> {
                val albumId = detailRoute?.removePrefix("album:")?.toLongOrNull()
                albums.firstOrNull { it.id == albumId }?.title
            }

            detailRoute?.startsWith("artist:") == true -> {
                val name = detailRoute?.removePrefix("artist:").orEmpty()
                artists.firstOrNull { it.name == name }?.name
            }

            detailRoute?.startsWith("folder:") == true -> {
                val path = detailRoute?.removePrefix("folder:").orEmpty()
                folders.firstOrNull { it.path == path }?.name
            }

            else -> {
                null
            }
        }
    BackHandler(enabled = detailRoute != null) {
        detailRoute = null
    }
    Column(
        modifier = modifier.fillMaxSize().background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = { if (detailRoute != null) detailRoute = null else onBack() }) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    detailTitle ?: title,
                    modifier = Modifier.basicMarquee(),
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                )
                Text(
                    stringResource(R.string.selected_count_plain, selectedIds.size),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                )
            }
            TextButton(onClick = { onDone(selectedTracks) }, enabled = selectedIds.isNotEmpty()) {
                Text(stringResource(R.string.done))
            }
        }

        if (detailRoute == null) {
            SelectPickerTabs(
                selectedTab = selectedTab,
                onSelected = { selectedTab = it },
            )
        }

        RoundedPanelList(listState = rememberLazyListState(), topPadding = 0.dp) {
            if (detailRoute != null) {
                items(detailTracks, key = { it.id }) { track ->
                    SelectTrackRow(
                        track = track,
                        selected = track.id in selectedIdSet,
                        onClick = {
                            selectedIds = if (track.id in selectedIdSet) selectedIds - track.id else selectedIds + track.id
                        },
                    )
                }
                if (detailTracks.isEmpty()) item { EmptyInline(stringResource(R.string.no_tracks_found)) }
            } else {
                when (selectedTab) {
                    SelectPickerTab.Track -> {
                        items(tracks, key = { it.id }) { track ->
                            SelectTrackRow(
                                track = track,
                                selected = track.id in selectedIdSet,
                                onClick = {
                                    selectedIds = if (track.id in selectedIdSet) selectedIds - track.id else selectedIds + track.id
                                },
                            )
                        }
                        if (tracks.isEmpty()) item { EmptyInline(stringResource(R.string.no_tracks_found)) }
                    }

                    SelectPickerTab.Album -> {
                        items(albums, key = { it.id }) { album ->
                            MediaGroupRow(
                                artwork = album.tracks.firstOrNull()?.albumArtUri,
                                title = album.title,
                                subtitle = "${album.artist} | ${album.tracks.size} tracks",
                                onClick = { detailRoute = "album:${album.id}" },
                                modifier = Modifier.animateItem(),
                            )
                        }
                        if (albums.isEmpty()) item { EmptyInline(stringResource(R.string.no_albums_found)) }
                    }

                    SelectPickerTab.Artist -> {
                        items(artists, key = { it.name }) { artist ->
                            MediaGroupRow(
                                artwork = artist.tracks.firstOrNull()?.albumArtUri,
                                title = artist.name,
                                subtitle = "${artist.albums} albums | ${artist.tracks.size} tracks",
                                onClick = { detailRoute = "artist:${artist.name}" },
                                modifier = Modifier.animateItem(),
                            )
                        }
                        if (artists.isEmpty()) item { EmptyInline(stringResource(R.string.no_artists_found)) }
                    }

                    SelectPickerTab.Folder -> {
                        items(folders, key = { it.path }) { folder ->
                            MediaGroupRow(
                                artwork = folder.tracks.firstOrNull()?.albumArtUri,
                                title = folder.name,
                                subtitle = folder.path,
                                folder = true,
                                onClick = { detailRoute = "folder:${folder.path}" },
                                modifier = Modifier.animateItem(),
                            )
                        }
                        if (folders.isEmpty()) item { EmptyInline(stringResource(R.string.no_folders_found)) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SelectPickerTabs(
    selectedTab: SelectPickerTab,
    onSelected: (SelectPickerTab) -> Unit,
) {
    LazyRow(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = PaddingValues(horizontal = 20.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        items(SelectPickerTab.entries, key = { it.name }) { tab ->
            val selected = selectedTab == tab
            Surface(
                shape = RoundedCornerShape(18.dp),
                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainer,
                contentColor = if (selected) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(bottom = 16.dp).clickable { onSelected(tab) },
            ) {
                Text(
                    text = tab.label(),
                    modifier = Modifier.padding(horizontal = 18.dp, vertical = 8.dp),
                    fontSize = 15.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                )
            }
        }
    }
}

@Composable
private fun SelectPickerTab.label(): String =
    when (this) {
        SelectPickerTab.Track -> stringResource(R.string.track)
        SelectPickerTab.Album -> stringResource(R.string.album)
        SelectPickerTab.Artist -> stringResource(R.string.artist)
        SelectPickerTab.Folder -> stringResource(R.string.folder)
    }

@Composable
private fun AddToPlaylistScreen(
    tracks: List<Track>,
    playlists: List<PlaylistGroup>,
    currentQueue: List<Track>,
    isFavorite: Boolean,
    onBack: () -> Unit,
    onCreatePlaylist: (String) -> Unit,
    onAddToCurrent: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAdd: (PlaylistGroup) -> Unit,
    modifier: Modifier = Modifier,
) {
    var createDialog by rememberSaveable { mutableStateOf(false) }
    var playlistName by rememberSaveable { mutableStateOf("") }
    val focusRequester = remember { FocusRequester() }
    val primaryTrack = tracks.firstOrNull()
    val targetSubtitle =
        primaryTrack?.title?.takeIf { tracks.size == 1 }
            ?: stringResource(R.string.tracks_count, tracks.size)
    if (createDialog) {
        LaunchedEffect(Unit) {
            focusRequester.requestFocus()
        }

        AlertDialog(
            onDismissRequest = { createDialog = false },
            title = {
                Text(stringResource(R.string.create_playlist))
            },
            text = {
                OutlinedTextField(
                    value = playlistName,
                    onValueChange = {
                        if (it.length <= 64) {
                            playlistName = it
                        }
                    },
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .focusRequester(focusRequester),
                    singleLine = true,
                    shape = RoundedCornerShape(16.dp),
                    label = {
                        Text(stringResource(R.string.playlist_name))
                    },
                    placeholder = {
                        Text("My Playlist")
                    },
                    leadingIcon = {
                        Icon(
                            Icons.Rounded.QueueMusic,
                            contentDescription = null,
                        )
                    },
                    supportingText = {
                        Text("${playlistName.length}/64")
                    },
                    keyboardOptions =
                        KeyboardOptions(
                            capitalization = KeyboardCapitalization.Words,
                            imeAction = ImeAction.Done,
                        ),
                    keyboardActions =
                        KeyboardActions(
                            onDone = {
                                val name = playlistName.trim()
                                if (name.isNotEmpty()) {
                                    createDialog = false
                                    playlistName = ""
                                    onCreatePlaylist(name)
                                }
                            },
                        ),
                )
            },
            confirmButton = {
                TextButton(
                    enabled = playlistName.isNotBlank(),
                    onClick = {
                        val name = playlistName.trim()
                        if (name.isNotEmpty()) {
                            createDialog = false
                            playlistName = ""
                            onCreatePlaylist(name)
                        }
                    },
                ) {
                    Text(stringResource(R.string.next))
                }
            },
            dismissButton = {
                TextButton(
                    onClick = { createDialog = false },
                ) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    Column(
        modifier = modifier.fillMaxSize().background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    stringResource(R.string.add_to),
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 26.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    primaryTrack?.title ?: stringResource(R.string.no_track_selected),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                    maxLines = 1,
                )
            }
        }
        RoundedPanelList(listState = rememberLazyListState(), topPadding = 0.dp) {
            item {
                AddToActionRow(
                    icon = Icons.Default.Add,
                    title = stringResource(R.string.create_new_playlist),
                    subtitle = targetSubtitle,
                    enabled = tracks.isNotEmpty(),
                    showDivider = true,
                    onClick = { createDialog = true },
                )
            }
            item {
                AddToActionRow(
                    icon = Icons.Default.LibraryMusic,
                    title = stringResource(R.string.current_playlist),
                    subtitle =
                        if (currentQueue.isEmpty()) {
                            stringResource(
                                R.string.no_active_playlist,
                            )
                        } else {
                            stringResource(R.string.tracks_count, currentQueue.size)
                        },
                    enabled = tracks.isNotEmpty(),
                    showDivider = true,
                    onClick = onAddToCurrent,
                )
            }
            item {
                AddToActionRow(
                    icon = if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                    title = stringResource(R.string.favorite),
                    subtitle =
                        if (isFavorite) {
                            stringResource(
                                R.string.remove_from_favorite_tracks,
                            )
                        } else {
                            stringResource(R.string.add_to_favorite_tracks)
                        },
                    enabled = tracks.size == 1,
                    showDivider = true,
                    onClick = onToggleFavorite,
                )
            }
            val custom =
                playlists.filterNot {
                    it.id in
                        setOf(PLAYLIST_RECENTLY_ADDED, PLAYLIST_MOST_PLAYED, PLAYLIST_JUST_PLAYED, PLAYLIST_FAVORITE_TRACK)
                }
            if (custom.isEmpty()) {
                item { EmptyInline(stringResource(R.string.no_custom_playlists_found)) }
            } else {
                itemsIndexed(custom, key = { _, playlist -> playlist.id }) { index, playlist ->
                    PlaylistRowWithDivider(
                        playlist = playlist,
                        showDivider = index != custom.lastIndex,
                        onClick = { onAdd(playlist) },
                        modifier = Modifier.animateItem(),
                    )
                }
            }
        }
    }
}

@Composable
private fun AddToActionRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
    subtitle: String,
    enabled: Boolean,
    showDivider: Boolean,
    onClick: () -> Unit,
) {
    Column {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clickable(enabled = enabled, onClick = onClick)
                    .alpha(if (enabled) 1f else 0.5f)
                    .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                modifier = Modifier.size(52.dp),
                shape = RoundedCornerShape(13.dp),
                color = MaterialTheme.colorScheme.surfaceVariant,
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                }
            }
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 14.dp),
            ) {
                Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 18.sp)
                Text(
                    subtitle,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp,
                )
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 66.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun SelectTrackRow(
    track: Track,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = selected, onCheckedChange = { onClick() })
        AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
        Column(modifier = Modifier.weight(1f).padding(start = 12.dp)) {
            Text(track.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 16.sp)
            Text(
                track.artist,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
            )
        }
    }
}

private data class FavoriteCardItem(
    val type: String,
    val key: String,
    val title: String,
    val subtitle: String,
    val artwork: Uri?,
    val tracks: List<Track> = emptyList(),
    val artist: ArtistGroup? = null,
    val album: AlbumGroup? = null,
    val folder: FolderGroup? = null,
    val playlist: PlaylistGroup? = null,
    val addedAt: Long,
)

private val FavoriteCardItem.selectionKey: String
    get() = "$type:$key"

private fun LibraryState.favoriteCards(): List<FavoriteCardItem> {
    val cards = mutableListOf<FavoriteCardItem>()
    val trackAddedAt =
        favoriteItems
            .filter { it.type == FavoriteType.Track }
            .maxOfOrNull { it.addedAt }
    if (favoriteTracks.isNotEmpty()) {
        val favoriteTrackPlaylist =
            PlaylistGroup(
                id = PLAYLIST_FAVORITE_TRACK,
                title = "Favorite track",
                tracks = favoriteTracks,
                artwork = favoriteTracks.firstOrNull()?.albumArtUri,
            )
        cards +=
            FavoriteCardItem(
                type = FavoriteType.Track,
                key = "favorite-tracks",
                title = favoriteTrackPlaylist.title,
                subtitle = "${favoriteTrackPlaylist.tracks.size} tracks",
                artwork = favoriteTrackPlaylist.artwork,
                tracks = favoriteTrackPlaylist.tracks,
                playlist = favoriteTrackPlaylist,
                addedAt = trackAddedAt ?: 0L,
            )
    }
    favoriteItems.forEach { favorite ->
        when (favorite.type) {
            FavoriteType.Artist -> {
                artists.firstOrNull { it.name == favorite.key }?.let { artist ->
                    cards +=
                        FavoriteCardItem(
                            type = FavoriteType.Artist,
                            key = favorite.key,
                            title = artist.name,
                            subtitle = "${artist.albums} albums | ${artist.tracks.size} tracks",
                            artwork = artist.tracks.firstOrNull()?.albumArtUri,
                            artist = artist,
                            addedAt = favorite.addedAt,
                        )
                }
            }

            FavoriteType.Folder -> {
                folders.firstOrNull { it.path == favorite.key }?.let { folder ->
                    cards +=
                        FavoriteCardItem(
                            type = FavoriteType.Folder,
                            key = favorite.key,
                            title = folder.name,
                            subtitle = folder.path,
                            artwork = folder.tracks.firstOrNull()?.albumArtUri,
                            folder = folder,
                            addedAt = favorite.addedAt,
                        )
                }
            }

            FavoriteType.Album -> {
                favorite.key
                    .toLongOrNull()
                    ?.let { albumId -> albums.firstOrNull { it.id == albumId } }
                    ?.let { album ->
                        cards +=
                            FavoriteCardItem(
                                type = FavoriteType.Album,
                                key = favorite.key,
                                title = album.title,
                                subtitle = "${album.artist} | ${album.tracks.size} tracks",
                                artwork = album.tracks.firstOrNull()?.albumArtUri,
                                album = album,
                                addedAt = favorite.addedAt,
                            )
                    }
            }

            FavoriteType.Playlist -> {
                playlists
                    .firstOrNull { it.id == favorite.key && it.id.startsWith(CUSTOM_PLAYLIST_PREFIX) }
                    ?.let { playlist ->
                        cards +=
                            FavoriteCardItem(
                                type = FavoriteType.Playlist,
                                key = favorite.key,
                                title = playlist.title,
                                subtitle = "${playlist.tracks.size} tracks",
                                artwork = playlist.artwork,
                                tracks = playlist.tracks,
                                playlist = playlist,
                                addedAt = favorite.addedAt,
                            )
                    }
            }
        }
    }
    val distinctCards = cards.distinctBy { it.type to it.key }
    val favoriteTrackCard = distinctCards.firstOrNull { it.type == FavoriteType.Track }
    val otherCards =
        distinctCards
            .filterNot { it.type == FavoriteType.Track }
            .sortedByDescending { it.addedAt }
    return listOfNotNull(favoriteTrackCard) + otherCards
}

private fun LibraryState.smartPlaylists(): List<PlaylistGroup> {
    if (tracks.isEmpty()) return emptyList()
    val latestDateAdded = tracks.maxOfOrNull { it.dateAddedMs } ?: 0L
    val recentlyAdded =
        if (latestDateAdded <= 0L) {
            tracks.sortedByDescending { it.dateAddedMs }.take(50)
        } else {
            val windowStart = latestDateAdded - 7L * 24L * 60L * 60L * 1_000L
            tracks
                .filter { it.dateAddedMs >= windowStart }
                .sortedByDescending { it.dateAddedMs }
        }
    val mostPlayed =
        tracks
            .filter { (trackStats[it.id]?.playCount ?: 0) > 0 }
            .sortedWith(
                compareByDescending<Track> { trackStats[it.id]?.playCount ?: 0 }
                    .thenByDescending { trackStats[it.id]?.lastPlayed ?: 0L }
                    .thenBy(String.CASE_INSENSITIVE_ORDER) { it.title },
            ).take(50)
    val justPlayed =
        tracks
            .filter { (trackStats[it.id]?.lastPlayed ?: 0L) > 0L }
            .sortedByDescending { trackStats[it.id]?.lastPlayed ?: 0L }
            .take(50)
    val favoriteTracksByDate =
        favoriteItems
            .filter { it.type == FavoriteType.Track }
            .sortedByDescending { it.addedAt }
            .mapNotNull { favorite -> favorite.key.toLongOrNull()?.let { trackId -> tracks.firstOrNull { it.id == trackId } } }
    return listOf(
        PlaylistGroup(PLAYLIST_RECENTLY_ADDED, "Recently added", recentlyAdded, recentlyAdded.firstOrNull()?.albumArtUri),
        PlaylistGroup(PLAYLIST_MOST_PLAYED, "Most played", mostPlayed, mostPlayed.firstOrNull()?.albumArtUri),
        PlaylistGroup(PLAYLIST_JUST_PLAYED, "Just played", justPlayed, justPlayed.firstOrNull()?.albumArtUri),
        PlaylistGroup(PLAYLIST_FAVORITE_TRACK, "Favorite track", favoriteTracksByDate, favoriteTracksByDate.firstOrNull()?.albumArtUri),
    )
}

private fun LibraryState.findPlaylist(id: String): PlaylistGroup? =
    smartPlaylists().firstOrNull { it.id == id }
        ?: playlists.firstOrNull { it.id == id || it.title == id }

private fun LibraryState.customPlaylistComparator(sort: PlaylistListSort): Comparator<PlaylistGroup> =
    when (sort) {
        PlaylistListSort.Name -> {
            compareBy(String.CASE_INSENSITIVE_ORDER) { playlist: PlaylistGroup -> playlist.title }
        }

        PlaylistListSort.DateAdded -> {
            compareByDescending<PlaylistGroup> { it.createdAt }
                .thenBy(String.CASE_INSENSITIVE_ORDER) { it.title }
        }

        PlaylistListSort.DatePlayed -> {
            compareByDescending<PlaylistGroup> { playlist ->
                playlist.tracks.maxOfOrNull { track -> trackStats[track.id]?.lastPlayed ?: 0L } ?: 0L
            }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.title }
        }
    }

@Composable
private fun TrackTab(
    library: LibraryState,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    editStartRequest: Int,
    selectAllRequest: Int,
    onEditSelectionChanged: (Int, Boolean) -> Unit,
) {
    val listState = rememberHomeLazyListState()
    val preferences = rememberSortPreferences()
    val context = LocalContext.current
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedIds by rememberSaveable { mutableStateOf(emptyList<Long>()) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var sort by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(SORT_TRACK, TrackSort.Name, TrackSort.entries))
    }
    val tracks = remember(library.tracks, sort) { library.tracks.sortedBy(sort) }
    val selectedTracks = remember(tracks, selectedIds) { tracks.filter { it.id in selectedIds.toSet() } }
    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedIds = emptyList()
    }
    LaunchedEffect(editStartRequest) {
        if (editStartRequest > 0 && tracks.isNotEmpty()) editMode = true
    }
    LaunchedEffect(editMode, selectedIds, tracks) {
        onEditSelectionChanged(
            if (editMode) selectedIds.size else 0,
            editMode && tracks.isNotEmpty() && selectedIds.size == tracks.size,
        )
    }
    LaunchedEffect(selectAllRequest) {
        if (editMode && selectAllRequest > 0) {
            selectedIds =
                if (selectedIds.size == tracks.size) {
                    emptyList()
                } else {
                    tracks.map { it.id }
                }
        }
    }
    BackHandler(enabled = editMode) {
        editMode = false
    }
    if (confirmDelete) {
        ConfirmPermanentDeleteDialog(
            onConfirm = {
                confirmDelete = false
                onDeleteTracksPermanently(selectedTracks)
                editMode = false
            },
            onDismiss = { confirmDelete = false },
        )
    }
    val alphabetIndexes =
        remember(tracks, sort) {
            if (sort == TrackSort.Name) tracks.alphabetIndexes(positionOffset = 1) { it.title } else emptyList()
        }
    Box(modifier = Modifier.fillMaxSize()) {
        IndexedListWithRail(listState = listState, alphabetIndexes = alphabetIndexes) {
            item {
                SortHeader(
                    label = stringResource(sort.labelRes),
                    options = TrackSort.entries.map { stringResource(it.labelRes) },
                    onOptionSelected = { label ->
                        TrackSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let {
                            sort = it
                            preferences.saveSort(SORT_TRACK, it.name)
                        }
                    },
                )
            }
            items(tracks, key = { it.id }) { track ->
                if (editMode) {
                    SelectableTrackRow(
                        track = track,
                        selected = track.id in selectedIds,
                        onClick = { selectedIds = if (track.id in selectedIds) selectedIds - track.id else selectedIds + track.id },
                        modifier = Modifier.animateItem(),
                    )
                } else {
                    TrackRow(
                        track = track,
                        onClick = { onTrackClick(track, tracks) },
                        currentTrackId = currentTrackId,
                        onMenuClick = { onTrackMenu(track) },
                        onLongClick = {
                            editMode = true
                            selectedIds = listOf(track.id)
                        },
                        modifier = Modifier.animateItem(),
                    )
                }
            }
            if (tracks.isEmpty()) item { EmptyInline(stringResource(R.string.no_tracks_found)) }
        }
        AnimatedVisibility(
            visible = editMode,
            modifier = Modifier.align(Alignment.BottomCenter),
            enter = slideInVertically(animationSpec = tween(220)) { it } + fadeIn(animationSpec = tween(180)),
            exit = slideOutVertically(animationSpec = tween(180)) { it } + fadeOut(animationSpec = tween(140)),
        ) {
            PlaylistEditBottomBar(
                hasSelection = selectedTracks.isNotEmpty(),
                showShare = false,
                onPlay = {
                    onReplaceCurrentQueue(selectedTracks)
                    editMode = false
                },
                onAdd = {
                    onAddTracksToRoute(selectedTracks)
                    editMode = false
                },
                onShare = {},
                onDelete = { confirmDelete = true },
            )
        }
    }
}

@Composable
private fun AlbumTab(
    library: LibraryState,
    sharedTransitionScope: SharedTransitionScope,
    animatedVisibilityScope: AnimatedVisibilityScope,
    onAlbumClick: (AlbumGroup) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    editStartRequest: Int,
    selectAllRequest: Int,
    onEditSelectionChanged: (Int, Boolean) -> Unit,
) {
    val gridState = rememberHomeLazyGridState()
    val preferences = rememberSortPreferences()
    val context = LocalContext.current
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedIds by rememberSaveable { mutableStateOf(emptyList<Long>()) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var sort by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(SORT_ALBUM, AlbumSort.Release, AlbumSort.entries))
    }
    val albums = remember(library.albums, sort) { library.albums.sortedBy(sort) }
    val selectedAlbums = remember(albums, selectedIds) { albums.filter { it.id in selectedIds.toSet() } }
    val selectedTracks = remember(selectedAlbums) { selectedAlbums.flatMap { it.tracks }.distinctBy { it.id } }
    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedIds = emptyList()
    }
    LaunchedEffect(editStartRequest) {
        if (editStartRequest > 0 && albums.isNotEmpty()) editMode = true
    }
    LaunchedEffect(editMode, selectedIds, albums) {
        onEditSelectionChanged(
            if (editMode) selectedIds.size else 0,
            editMode && albums.isNotEmpty() && selectedIds.size == albums.size,
        )
    }
    LaunchedEffect(selectAllRequest) {
        if (editMode && selectAllRequest > 0) {
            selectedIds =
                if (selectedIds.size == albums.size) {
                    emptyList()
                } else {
                    albums.map { it.id }
                }
        }
    }
    BackHandler(enabled = editMode) { editMode = false }
    if (confirmDelete) {
        ConfirmPermanentDeleteDialog(
            onConfirm = {
                confirmDelete = false
                onDeleteTracksPermanently(selectedTracks)
                editMode = false
            },
            onDismiss = { confirmDelete = false },
        )
    }
    Box(modifier = Modifier.fillMaxSize()) {
        RoundedGridPanel(
            state = gridState,
            bottomPadding = if (editMode) 128.dp else MINI_PLAYER_RESERVED_BOTTOM,
        ) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                SortHeader(
                    label = stringResource(sort.labelRes),
                    options = AlbumSort.entries.map { stringResource(it.labelRes) },
                    onOptionSelected = { label ->
                        AlbumSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let {
                            sort = it
                            preferences.saveSort(SORT_ALBUM, it.name)
                        }
                    },
                )
            }
            items(albums, key = { it.id }) { album ->
                ArtworkCard(
                    title = album.title,
                    subtitle = "${album.artist} | ${album.tracks.size} tracks",
                    artwork = album.tracks.firstOrNull()?.albumArtUri,
                    selectionVisible = editMode,
                    selected = editMode && album.id in selectedIds,
                    artworkModifier =
                        with(sharedTransitionScope) {
                            Modifier.sharedElement(
                                rememberSharedContentState(albumSharedKey(album.id)),
                                animatedVisibilityScope,
                            )
                        },
                    modifier =
                        Modifier
                            .animateItem()
                            .combinedClickable(
                                onClick = {
                                    if (editMode) {
                                        selectedIds = if (album.id in selectedIds) selectedIds - album.id else selectedIds + album.id
                                    } else {
                                        onAlbumClick(album)
                                    }
                                },
                                onLongClick = {
                                    editMode = true
                                    selectedIds = listOf(album.id)
                                },
                            ),
                )
            }
            if (albums.isEmpty()) {
                item(span = { GridItemSpan(maxLineSpan) }) { EmptyInline(stringResource(R.string.no_albums_found)) }
            }
        }
        GroupEditBottomBar(
            visible = editMode,
            selectedTracks = selectedTracks,
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onAddTracksToRoute = onAddTracksToRoute,
            onDelete = { confirmDelete = true },
            onExit = { editMode = false },
            modifier = Modifier.align(Alignment.BottomCenter),
        )
    }
}

@Composable
private fun AlbumDetailScreen(
    album: AlbumGroup,
    onBack: () -> Unit,
    onSettings: () -> Unit,
    onSearch: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    sharedTransitionScope: SharedTransitionScope,
    animatedVisibilityScope: AnimatedVisibilityScope,
    isFavorite: Boolean,
    onToggleFavorite: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val preferences = rememberSortPreferences()
    var subParentSort by rememberSaveable(album.id) {
        mutableStateOf(preferences.loadEnumSort(SORT_SUB_PARENT_PREFIX + album.id, SubParentSort.Name, SubParentSort.entries))
    }
    val albumTracks = remember(album.tracks) { album.tracks.sortedForAlbumPlayback() }
    val totalDurationMs = albumTracks.sumOf { it.durationMs.coerceAtLeast(0L) }
    val albumTrackGroups = remember(albumTracks, subParentSort) { albumTracks.groupForAlbumDetail(subParentSort) }
    val listState = rememberLazyListState()
    val headerHazeState = rememberHazeState()
    val collapseProgress by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 400f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = collapseProgress,
        animationSpec = tween(220),
        label = "album-header-haze",
    )
    LaunchedEffect(listState) {
        var wasScrolling = false
        var previousScrollY = listState.albumDetailScrollY()
        var flingDirection = 0

        snapshotFlow {
            Triple(
                listState.isScrollInProgress,
                listState.firstVisibleItemIndex,
                listState.firstVisibleItemScrollOffset,
            )
        }.collect { (isScrolling, _, _) ->
            val scrollY = listState.albumDetailScrollY()
            if (isScrolling) {
                if (!wasScrolling) {
                    flingDirection = 0
                    previousScrollY = scrollY
                }
                val delta = scrollY - previousScrollY
                if (delta > ALBUM_SNAP_FLING_DELTA_PX) {
                    flingDirection = 1
                } else if (delta < -ALBUM_SNAP_FLING_DELTA_PX) {
                    flingDirection = -1
                }
                previousScrollY = scrollY
                wasScrolling = true
            } else if (wasScrolling) {
                wasScrolling = false
                if (listState.firstVisibleItemIndex == 0) {
                    val targetCollapsed =
                        when {
                            flingDirection > 0 -> true
                            flingDirection < 0 -> false
                            collapseProgress >= ALBUM_SNAP_EXPAND_THRESHOLD -> true
                            else -> false
                        }
                    listState.animateScrollToItem(if (targetCollapsed) 1 else 0)
                }
            }
        }
    }

    Box(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(top = 72.dp, bottom = 116.dp),
        ) {
            item {
                AlbumHeader(
                    album = album,
                    albumTracks = albumTracks,
                    totalDurationMs = totalDurationMs,
                    coverModifier =
                        with(sharedTransitionScope) {
                            Modifier.sharedElement(
                                rememberSharedContentState(albumSharedKey(album.id)),
                                animatedVisibilityScope,
                            )
                        },
                )
            }

            item {
                AlbumTrackListHeader(
                    albumTracks = albumTracks,
                    albumTrackGroups = albumTrackGroups,
                    subParentSort = subParentSort,
                    onSubParentSortSelected = {
                        subParentSort = it
                        preferences.saveSort(SORT_SUB_PARENT_PREFIX + album.id, it.name)
                    },
                    onTrackClick = onTrackClick,
                )
            }
            if (albumTracks.isEmpty()) {
                item {
                    Surface(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(bottomStart = 32.dp, bottomEnd = 32.dp),
                        color = tabContentContainerColor(),
                    ) {
                        EmptyInline(stringResource(R.string.no_tracks_found))
                    }
                }
            } else {
                albumTrackGroups.forEachIndexed { groupIndex, group ->
                    if (albumTrackGroups.size > 1) {
                        item(key = "album-group-${group.name}") {
                            Surface(
                                modifier = Modifier.fillMaxWidth(),
                                color = tabContentContainerColor(),
                            ) {
                                Text(
                                    text = group.name,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .padding(
                                                start = 20.dp,
                                                top = if (groupIndex == 0) 10.dp else 22.dp,
                                                end = 20.dp,
                                                bottom = 8.dp,
                                            ),
                                )
                            }
                        }
                    }
                    itemsIndexed(group.tracks, key = { _, track -> "album-${group.name}-${track.id}" }) { index, track ->
                        val isLastTrack = groupIndex == albumTrackGroups.lastIndex && index == group.tracks.lastIndex
                        Surface(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .animateItem(),
                            shape =
                                if (isLastTrack) {
                                    RoundedCornerShape(bottomStart = 32.dp, bottomEnd = 32.dp)
                                } else {
                                    RoundedCornerShape(0.dp)
                                },
                            color = tabContentContainerColor(),
                        ) {
                            Column(
                                modifier =
                                    Modifier
                                        .padding(horizontal = 20.dp)
                                        .padding(bottom = if (isLastTrack) 14.dp else 0.dp),
                            ) {
                                AlbumTrackRow(
                                    index = index + 1,
                                    track = track,
                                    showDivider = !isLastTrack,
                                    onClick = { onTrackClick(track, albumTracks) },
                                    currentTrackId = currentTrackId,
                                    onMenuClick = { onTrackMenu(track) },
                                )
                            }
                        }
                    }
                }
            }
        }

        AlbumTopBar(
            album = album,
            titleAlpha = collapseProgress,
            isFavorite = isFavorite,
            onBack = onBack,
            onToggleFavorite = onToggleFavorite,
            onSearch = onSearch,
            onSettings = onSettings,
            hazeState = headerHazeState,
            hazeProgress = headerHazeProgress,
            modifier = Modifier.align(Alignment.TopCenter),
        )
    }
}

@Composable
private fun navigationHazeStyle(progress: Float = 1f): HazeStyle =
    HazeStyle(
        backgroundColor = MaterialTheme.colorScheme.surface.copy(alpha = progress),
        blurRadius = 24.dp * progress,
        tint = HazeTint(MaterialTheme.colorScheme.surface.copy(alpha = 0.42f * progress)),
    )

@Composable
private fun AlbumTopBar(
    album: AlbumGroup,
    titleAlpha: Float,
    isFavorite: Boolean,
    onBack: () -> Unit,
    onToggleFavorite: () -> Unit,
    onSearch: () -> Unit,
    onSettings: () -> Unit,
    hazeState: HazeState = rememberHazeState(),
    hazeProgress: Float = 0f,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .hazeEffect(state = hazeState, style = navigationHazeStyle(hazeProgress))
                .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) {
            Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
        }
        Text(
            text = album.title,
            color = MaterialTheme.colorScheme.primary,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier =
                Modifier
                    .weight(1f)
                    .alpha(titleAlpha),
        )
        IconButton(onClick = onToggleFavorite) {
            Icon(
                if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                contentDescription = stringResource(R.string.favorite_album),
                tint = MaterialTheme.colorScheme.primary,
            )
        }
        IconButton(onClick = onSearch) {
            Icon(Icons.Default.Search, contentDescription = stringResource(R.string.search), tint = MaterialTheme.colorScheme.primary)
        }
        IconButton(onClick = onSettings) {
            Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu), tint = MaterialTheme.colorScheme.primary)
        }
    }
}

@Composable
private fun AlbumHeader(
    album: AlbumGroup,
    albumTracks: List<Track>,
    totalDurationMs: Long,
    coverModifier: Modifier = Modifier,
) {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 28.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        AlbumArt(
            albumTracks.firstOrNull()?.albumArtUri,
            coverModifier.size(110.dp),
            RoundedCornerShape(24.dp),
        )
        Text(
            text = album.title,
            modifier = Modifier.padding(top = 24.dp),
            color = MaterialTheme.colorScheme.primary,
            fontSize = 25.sp,
            lineHeight = 33.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = album.artist,
            modifier = Modifier.padding(top = 16.dp),
            color = MaterialTheme.colorScheme.primary,
            fontSize = 17.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = stringResource(R.string.tracks_duration, albumTracks.size, totalDurationMs.formatDuration()),
            modifier = Modifier.padding(top = 8.dp, bottom = 26.dp),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 15.sp,
        )
    }
}

@Composable
private fun AlbumTrackListHeader(
    albumTracks: List<Track>,
    albumTrackGroups: List<AlbumTrackGroup>,
    subParentSort: SubParentSort,
    onSubParentSortSelected: (SubParentSort) -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
) {
    val context = LocalContext.current
    Surface(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(top = 8.dp),
        shape = RoundedCornerShape(topStart = 32.dp, topEnd = 32.dp),
        color = tabContentContainerColor(),
    ) {
        Column(
            modifier = Modifier.padding(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 8.dp),
        ) {
            AlbumTrackListActions(
                albumTracks = albumTracks,
                onTrackClick = onTrackClick,
            )
            if (albumTrackGroups.size > 1) {
                SortHeader(
                    label = stringResource(subParentSort.labelRes),
                    options = SubParentSort.entries.map { stringResource(it.labelRes) },
                    onOptionSelected = { label ->
                        SubParentSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let(onSubParentSortSelected)
                    },
                    modifier = Modifier.padding(top = 12.dp),
                )
            }
        }
    }
}

@Composable
private fun AlbumTrackListActions(
    albumTracks: List<Track>,
    onTrackClick: (Track, List<Track>) -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.End,
    ) {
        Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceVariant) {
            IconButton(
                onClick = {
                    val shuffledTracks = albumTracks.shuffled()
                    shuffledTracks.firstOrNull()?.let { onTrackClick(it, shuffledTracks) }
                },
                modifier = Modifier.size(42.dp),
            ) {
                Icon(Icons.Default.Shuffle, contentDescription = stringResource(R.string.shuffle))
            }
        }
        Surface(
            shape = CircleShape,
            color = MaterialTheme.colorScheme.primary,
            modifier = Modifier.padding(start = 12.dp),
        ) {
            IconButton(
                onClick = { albumTracks.firstOrNull()?.let { onTrackClick(it, albumTracks) } },
                modifier = Modifier.size(42.dp),
            ) {
                Icon(
                    Icons.Default.PlayArrow,
                    contentDescription = stringResource(R.string.play),
                    tint = MaterialTheme.colorScheme.onPrimary,
                )
            }
        }
    }
}

@Composable
private fun ArtistTab(
    library: LibraryState,
    onArtistClick: (ArtistGroup) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    editStartRequest: Int,
    selectAllRequest: Int,
    onEditSelectionChanged: (Int, Boolean) -> Unit,
) {
    val listState = rememberHomeLazyListState()
    val preferences = rememberSortPreferences()
    val context = LocalContext.current
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedNames by rememberSaveable { mutableStateOf(emptyList<String>()) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var sort by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(SORT_ARTIST, ArtistSort.Name, ArtistSort.entries))
    }
    val artists = remember(library.artists, sort) { library.artists.sortedBy(sort) }
    val selectedArtists = remember(artists, selectedNames) { artists.filter { it.name in selectedNames.toSet() } }
    val selectedTracks = remember(selectedArtists) { selectedArtists.flatMap { it.tracks }.distinctBy { it.id } }
    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedNames = emptyList()
    }
    LaunchedEffect(editStartRequest) {
        if (editStartRequest > 0 && artists.isNotEmpty()) editMode = true
    }
    LaunchedEffect(editMode, selectedNames, artists) {
        onEditSelectionChanged(
            if (editMode) selectedNames.size else 0,
            editMode && artists.isNotEmpty() && selectedNames.size == artists.size,
        )
    }
    LaunchedEffect(selectAllRequest) {
        if (editMode && selectAllRequest > 0) {
            selectedNames =
                if (selectedNames.size == artists.size) {
                    emptyList()
                } else {
                    artists.map { it.name }
                }
        }
    }
    BackHandler(enabled = editMode) { editMode = false }
    if (confirmDelete) {
        ConfirmPermanentDeleteDialog(
            onConfirm = {
                confirmDelete = false
                onDeleteTracksPermanently(selectedTracks)
                editMode = false
            },
            onDismiss = { confirmDelete = false },
        )
    }
    val alphabetIndexes =
        remember(artists, sort) {
            if (sort == ArtistSort.Name) artists.alphabetIndexes(positionOffset = 1) { it.name } else emptyList()
        }
    Box(modifier = Modifier.fillMaxSize()) {
        IndexedListWithRail(listState = listState, alphabetIndexes = alphabetIndexes) {
            item {
                SortHeader(
                    label = stringResource(sort.labelRes),
                    options = ArtistSort.entries.map { stringResource(it.labelRes) },
                    onOptionSelected = { label ->
                        ArtistSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let {
                            sort = it
                            preferences.saveSort(SORT_ARTIST, it.name)
                        }
                    },
                )
            }
            items(artists, key = { it.name }) { artist ->
                if (editMode) {
                    SelectableMediaGroupRow(
                        artwork = artist.tracks.firstOrNull()?.albumArtUri,
                        title = artist.name,
                        subtitle = "${artist.albums} albums | ${artist.tracks.size} tracks",
                        selected = artist.name in selectedNames,
                        onClick = {
                            selectedNames =
                                if (artist.name in selectedNames) selectedNames - artist.name else selectedNames + artist.name
                        },
                        modifier = Modifier.animateItem(),
                    )
                } else {
                    MediaGroupRow(
                        artwork = artist.tracks.firstOrNull()?.albumArtUri,
                        title = artist.name,
                        subtitle = "${artist.albums} albums | ${artist.tracks.size} tracks",
                        onClick = { onArtistClick(artist) },
                        onLongClick = {
                            editMode = true
                            selectedNames = listOf(artist.name)
                        },
                        modifier = Modifier.animateItem(),
                    )
                }
            }
            if (artists.isEmpty()) item { EmptyInline(stringResource(R.string.no_artists_found)) }
        }
        GroupEditBottomBar(
            visible = editMode,
            selectedTracks = selectedTracks,
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onAddTracksToRoute = onAddTracksToRoute,
            onDelete = { confirmDelete = true },
            onExit = { editMode = false },
            modifier = Modifier.align(Alignment.BottomCenter),
        )
    }
}

private enum class ArtistDetailTab(
    @StringRes val labelRes: Int,
) {
    Track(R.string.track),
    Album(R.string.album),
}

@Composable
private fun ArtistDetailScreen(
    artist: ArtistGroup,
    albums: List<AlbumGroup>,
    onBack: () -> Unit,
    onSettings: () -> Unit,
    onSearch: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onAlbumClick: (AlbumGroup) -> Unit,
    isFavorite: Boolean,
    onToggleFavorite: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs = ArtistDetailTab.entries
    val pagerState = rememberPagerState(initialPage = 0) { tabs.size }
    val coroutineScope = rememberCoroutineScope()
    val artistTracks = remember(artist.tracks) { artist.tracks.sortedForArtistPlayback() }
    val artistAlbums =
        remember(albums) {
            albums.sortedWith(
                compareBy<AlbumGroup>({
                    it.releaseYear().takeIf { year ->
                        year > 0
                    } ?: Int.MAX_VALUE
                }, { it.title.lowercase() }),
            )
        }

    Column(
        modifier =
            modifier
                .fillMaxSize()
                .background(appBackgroundContainerColor()),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Text(
                text = artist.name,
                color = MaterialTheme.colorScheme.primary,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            IconButton(onClick = onToggleFavorite) {
                Icon(
                    if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                    contentDescription = stringResource(R.string.favorite_artist),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            IconButton(onClick = onSearch) {
                Icon(Icons.Default.Search, contentDescription = stringResource(R.string.search), tint = MaterialTheme.colorScheme.primary)
            }
            IconButton(onClick = onSettings) {
                Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu), tint = MaterialTheme.colorScheme.primary)
            }
        }

        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            tabs.forEachIndexed { index, tab ->
                val selected = pagerState.currentPage == index
                Surface(
                    modifier =
                        Modifier
                            .weight(1f)
                            .padding(horizontal = 8.dp)
                            .clickable {
                                coroutineScope.launch { pagerState.animateScrollToPage(index) }
                            },
                    shape = RoundedCornerShape(20.dp),
                    color = if (selected) MaterialTheme.colorScheme.surfaceVariant else Color.Transparent,
                ) {
                    Text(
                        text =
                            stringResource(
                                R.string.tab_count,
                                stringResource(tab.labelRes),
                                if (tab == ArtistDetailTab.Track) artistTracks.size else artistAlbums.size,
                            ),
                        color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 15.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(vertical = 10.dp),
                    )
                }
            }
        }

        HorizontalPager(
            state = pagerState,
            modifier = Modifier.fillMaxSize(),
        ) { page ->
            when (tabs[page]) {
                ArtistDetailTab.Track -> {
                    ArtistTrackTab(
                        albums = artistAlbums,
                        tracks = artistTracks,
                        onTrackClick = onTrackClick,
                        currentTrackId = currentTrackId,
                        onTrackMenu = onTrackMenu,
                    )
                }

                ArtistDetailTab.Album -> {
                    ArtistAlbumTab(
                        albums = artistAlbums,
                        onAlbumClick = onAlbumClick,
                    )
                }
            }
        }
    }
}

@Composable
private fun ArtistTrackTab(
    albums: List<AlbumGroup>,
    tracks: List<Track>,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
) {
    LazyColumn(
        modifier =
            Modifier
                .fillMaxSize()
                .padding(top = 8.dp)
                .clip(RoundedCornerShape(topStart = 32.dp, topEnd = 32.dp))
                .background(tabContentContainerColor()),
        contentPadding = PaddingValues(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 116.dp),
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.End,
            ) {
                Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceVariant) {
                    IconButton(
                        onClick = {
                            val shuffledTracks = tracks.shuffled()
                            shuffledTracks.firstOrNull()?.let { onTrackClick(it, shuffledTracks) }
                        },
                        modifier = Modifier.size(42.dp),
                    ) {
                        Icon(Icons.Default.Shuffle, contentDescription = stringResource(R.string.shuffle))
                    }
                }
                Surface(
                    shape = CircleShape,
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.padding(start = 12.dp),
                ) {
                    IconButton(
                        onClick = { tracks.firstOrNull()?.let { onTrackClick(it, tracks) } },
                        modifier = Modifier.size(42.dp),
                    ) {
                        Icon(
                            Icons.Default.PlayArrow,
                            contentDescription = stringResource(R.string.play),
                            tint = MaterialTheme.colorScheme.onPrimary,
                        )
                    }
                }
            }
        }

        val artistTrackList = tracks.sortedForArtistPlayback()
        itemsIndexed(artistTrackList, key = { _, track -> "artist-track-${track.id}" }) { index, track ->
            ArtistTrackRow(
                track = track,
                isCurrent = track.id == currentTrackId,
                showDivider = index != artistTrackList.lastIndex,
                onClick = { onTrackClick(track, artistTrackList) },
                onMenuClick = { onTrackMenu(track) },
            )
        }

        if (tracks.isEmpty()) item { EmptyInline(stringResource(R.string.no_tracks_found)) }
    }
}

@Composable
private fun ArtistAlbumHeader(album: AlbumGroup) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(top = 20.dp, bottom = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AlbumArt(album.tracks.firstOrNull()?.albumArtUri, Modifier.size(64.dp), RoundedCornerShape(16.dp))
        Column(
            modifier =
                Modifier
                    .weight(1f)
                    .padding(start = 16.dp),
        ) {
            Text(
                text = album.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 18.sp,
                color = MaterialTheme.colorScheme.onSurface,
            )
            Text(
                text = album.yearLabel(),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(top = 4.dp),
            )
        }
    }
}

@Composable
private fun ArtistAlbumTab(
    albums: List<AlbumGroup>,
    onAlbumClick: (AlbumGroup) -> Unit,
) {
    LazyVerticalGrid(
        columns = GridCells.Fixed(2),
        modifier =
            Modifier
                .fillMaxSize()
                .padding(top = 8.dp)
                .clip(RoundedCornerShape(topStart = 32.dp, topEnd = 32.dp))
                .background(tabContentContainerColor()),
        contentPadding = PaddingValues(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 116.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) { SortHeader(stringResource(R.string.sort_release)) }
        items(albums, key = { it.id }) { album ->
            ArtworkCard(
                title = album.title,
                subtitle = album.yearLabel(),
                artwork = album.tracks.firstOrNull()?.albumArtUri,
                modifier = Modifier.clickable { onAlbumClick(album) },
            )
        }
        if (albums.isEmpty()) {
            item(span = { GridItemSpan(maxLineSpan) }) { EmptyInline(stringResource(R.string.no_albums_found)) }
        }
    }
}

@Composable
private fun FolderTab(
    library: LibraryState,
    onFolderClick: (FolderGroup) -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onDeleteTracksPermanently: (List<Track>) -> Unit,
    onEditModeChanged: (Boolean) -> Unit,
    editStartRequest: Int,
    selectAllRequest: Int,
    onEditSelectionChanged: (Int, Boolean) -> Unit,
    onViewModeChanged: (Boolean) -> Unit = {},
) {
    val listState = rememberHomeLazyListState()
    val preferences = rememberSortPreferences()
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedPaths by rememberSaveable { mutableStateOf(emptyList<String>()) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var sort by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(SORT_FOLDER, FolderSort.Name, FolderSort.entries))
    }
    var viewMode by rememberSaveable {
        mutableStateOf(preferences.loadEnumSort(FOLDER_VIEW_MODE, FolderViewMode.Folder, FolderViewMode.entries))
    }
    var treePath by rememberSaveable { mutableStateOf(preferences.loadLastFolderTreePath()) }
    val folders = remember(library.folders, sort) { library.folders.sortedBy(sort) }
    val treeEntries = remember(library.folders) { library.folders.toFolderTreeEntries() }
    val selectedFolders = remember(folders, selectedPaths) { folders.filter { it.path in selectedPaths.toSet() } }
    val selectedTracks = remember(selectedFolders) { selectedFolders.flatMap { it.tracks }.distinctBy { it.id } }

    fun updateTreePath(path: List<String>) {
        treePath = path
        preferences.saveLastFolderTreePath(path)
    }

    LaunchedEffect(treeEntries) {
        if (!treeEntries.containsTreePath(treePath)) {
            updateTreePath(emptyList())
        }
    }

    LaunchedEffect(editMode) {
        onEditModeChanged(editMode)
        if (!editMode) selectedPaths = emptyList()
    }
    LaunchedEffect(viewMode) {
        if (viewMode == FolderViewMode.Tree) {
            editMode = false
            selectedPaths = emptyList()
        }
        onViewModeChanged(viewMode == FolderViewMode.Tree)
    }
    LaunchedEffect(editStartRequest) {
        if (editStartRequest > 0 && viewMode == FolderViewMode.Folder && folders.isNotEmpty()) editMode = true
    }
    LaunchedEffect(editMode, selectedPaths, folders) {
        onEditSelectionChanged(
            if (editMode) selectedPaths.size else 0,
            editMode && folders.isNotEmpty() && selectedPaths.size == folders.size,
        )
    }
    LaunchedEffect(selectAllRequest) {
        if (editMode && selectAllRequest > 0) {
            selectedPaths =
                if (selectedPaths.size == folders.size) {
                    emptyList()
                } else {
                    folders.map { it.path }
                }
        }
    }
    BackHandler(enabled = editMode) { editMode = false }
    BackHandler(enabled = viewMode == FolderViewMode.Tree && treePath.isNotEmpty() && !editMode) {
        updateTreePath(if (treePath.size <= 2) emptyList() else treePath.dropLast(1))
    }
    if (confirmDelete) {
        ConfirmPermanentDeleteDialog(
            onConfirm = {
                confirmDelete = false
                onDeleteTracksPermanently(selectedTracks)
                editMode = false
            },
            onDismiss = { confirmDelete = false },
        )
    }
    val alphabetIndexes =
        remember(folders, sort) {
            if (sort == FolderSort.Name) folders.alphabetIndexes(positionOffset = 1) { it.name } else emptyList()
        }
    Box(modifier = Modifier.fillMaxSize()) {
        if (viewMode == FolderViewMode.Folder) {
            IndexedListWithRail(listState = listState, alphabetIndexes = alphabetIndexes) {
                item {
                    FolderTabHeader(
                        sort = sort,
                        viewMode = viewMode,
                        onSortSelected = {
                            sort = it
                            preferences.saveSort(SORT_FOLDER, it.name)
                        },
                        onViewModeSelected = {
                            viewMode = it
                            preferences.saveSort(FOLDER_VIEW_MODE, it.name)
                        },
                    )
                }
                items(folders, key = { it.path }) { folder ->
                    if (editMode) {
                        SelectableMediaGroupRow(
                            artwork = folder.tracks.firstOrNull()?.albumArtUri,
                            title = folder.name,
                            subtitle = folder.path,
                            folder = true,
                            selected = folder.path in selectedPaths,
                            onClick = {
                                selectedPaths =
                                    if (folder.path in selectedPaths) selectedPaths - folder.path else selectedPaths + folder.path
                            },
                            modifier = Modifier.animateItem(),
                        )
                    } else {
                        MediaGroupRow(
                            artwork = folder.tracks.firstOrNull()?.albumArtUri,
                            title = folder.name,
                            subtitle = folder.path,
                            folder = true,
                            onClick = { onFolderClick(folder) },
                            onLongClick = {
                                editMode = true
                                selectedPaths = listOf(folder.path)
                            },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
                if (folders.isEmpty()) item { EmptyInline(stringResource(R.string.no_folders_found)) }
            }
        } else {
            FolderTreeContent(
                entries = treeEntries,
                sort = sort,
                viewMode = viewMode,
                treePath = treePath,
                onTreePathChange = ::updateTreePath,
                onSortSelected = {
                    sort = it
                    preferences.saveSort(SORT_FOLDER, it.name)
                },
                onViewModeSelected = {
                    viewMode = it
                    preferences.saveSort(FOLDER_VIEW_MODE, it.name)
                },
                onTrackClick = onTrackClick,
                currentTrackId = currentTrackId,
                onTrackMenu = onTrackMenu,
            )
        }
        if (viewMode == FolderViewMode.Folder) {
            GroupEditBottomBar(
                visible = editMode,
                selectedTracks = selectedTracks,
                onReplaceCurrentQueue = onReplaceCurrentQueue,
                onAddTracksToRoute = onAddTracksToRoute,
                onDelete = { confirmDelete = true },
                onExit = { editMode = false },
                modifier = Modifier.align(Alignment.BottomCenter),
            )
        }
    }
}

@Composable
@OptIn(ExperimentalAnimationApi::class)
private fun FolderTreeContent(
    entries: List<FolderTreeEntry>,
    sort: FolderSort,
    viewMode: FolderViewMode,
    treePath: List<String>,
    onTreePathChange: (List<String>) -> Unit,
    onSortSelected: (FolderSort) -> Unit,
    onViewModeSelected: (FolderViewMode) -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
) {
    Column(modifier = Modifier.fillMaxSize()) {
        if (treePath.size > 1) {
            FolderTreeBreadcrumb(
                treePath = treePath,
                onTreePathChange = onTreePathChange,
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp),
            )
        }
        AnimatedContent(
            targetState = treePath,
            transitionSpec = {
                val forward = targetState.size > initialState.size
                if (forward) {
                    slideIntoContainer(
                        towards = AnimatedContentTransitionScope.SlideDirection.Left,
                        animationSpec = tween(FOLDER_TREE_NAV_DUR),
                    ) + fadeIn(animationSpec = tween(FOLDER_TREE_NAV_DUR)) togetherWith
                        slideOutOfContainer(
                            towards = AnimatedContentTransitionScope.SlideDirection.Left,
                            animationSpec = tween(FOLDER_TREE_NAV_DUR),
                        ) + fadeOut(animationSpec = tween(FOLDER_TREE_NAV_DUR))
                } else {
                    slideIntoContainer(
                        towards = AnimatedContentTransitionScope.SlideDirection.Right,
                        animationSpec = tween(FOLDER_TREE_NAV_DUR),
                    ) + fadeIn(animationSpec = tween(FOLDER_TREE_NAV_DUR)) togetherWith
                        slideOutOfContainer(
                            towards = AnimatedContentTransitionScope.SlideDirection.Right,
                            animationSpec = tween(FOLDER_TREE_NAV_DUR),
                        ) + fadeOut(animationSpec = tween(FOLDER_TREE_NAV_DUR))
                }.using(SizeTransform(clip = false))
            },
            modifier =
                Modifier
                    .fillMaxSize(),
            label = "folder-tree-content",
        ) { currentTreePath ->
            val listState = rememberSaveable(currentTreePath, saver = LazyListState.Saver) { LazyListState() }
            val nodes = remember(entries, sort, currentTreePath) { entries.nodesAt(currentTreePath, sort) }
            val tracks = remember(entries, currentTreePath) { entries.tracksAt(currentTreePath) }
            val showTracks = currentTreePath.isNotEmpty() && tracks.isNotEmpty()

            LazyColumn(
                state = listState,
                modifier =
                    Modifier
                        .fillMaxSize()
                        .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                        .background(tabContentContainerColor()),
                contentPadding =
                    PaddingValues(
                        start = 12.dp,
                        top = 14.dp,
                        end = 12.dp,
                        bottom = MINI_PLAYER_RESERVED_BOTTOM,
                    ),
            ) {
                item {
                    FolderTabHeader(
                        sort = sort,
                        viewMode = viewMode,
                        onSortSelected = onSortSelected,
                        onViewModeSelected = onViewModeSelected,
                    )
                }
                if (currentTreePath.isEmpty()) {
                    FOLDER_TREE_ROOT_ORDER.forEach { root ->
                        val rootNodes = entries.nodesAt(listOf(root), sort)
                        if (rootNodes.isNotEmpty()) {
                            item(key = "tree-root-title-$root") {
                                Text(
                                    text = root,
                                    color = MaterialTheme.colorScheme.primary,
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .padding(top = 6.dp, bottom = 6.dp),
                                )
                            }
                            items(rootNodes, key = { it.key }) { node ->
                                MediaGroupRow(
                                    artwork = node.tracks.firstOrNull()?.albumArtUri,
                                    title = node.name,
                                    subtitle = node.subtitle,
                                    folder = true,
                                    onClick = { onTreePathChange(listOf(root, node.name)) },
                                    modifier = Modifier.animateItem(),
                                )
                            }
                        }
                    }
                }
                if (currentTreePath.isNotEmpty()) {
                    items(nodes, key = { it.key }) { node ->
                        MediaGroupRow(
                            artwork = node.tracks.firstOrNull()?.albumArtUri,
                            title = node.name,
                            subtitle = node.subtitle,
                            folder = true,
                            onClick = { onTreePathChange(currentTreePath + node.name) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
                if (showTracks) {
                    items(tracks, key = { it.id }) { track ->
                        TrackRow(
                            track = track,
                            onClick = { onTrackClick(track, tracks) },
                            currentTrackId = currentTrackId,
                            onMenuClick = { onTrackMenu(track) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
                if (entries.isEmpty()) {
                    item { EmptyInline(stringResource(R.string.no_folders_found)) }
                } else if (currentTreePath.isNotEmpty() && nodes.isEmpty() && !showTracks) {
                    item { EmptyInline(stringResource(R.string.no_tracks_found)) }
                }
            }
        }
    }
}

@Composable
private fun FolderTabHeader(
    sort: FolderSort,
    viewMode: FolderViewMode,
    onSortSelected: (FolderSort) -> Unit,
    onViewModeSelected: (FolderViewMode) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SortHeader(
            label = stringResource(sort.labelRes),
            modifier = Modifier.weight(1f),
            options = FolderSort.entries.map { stringResource(it.labelRes) },
            onOptionSelected = { label ->
                FolderSort.entries.firstOrNull { context.getString(it.labelRes) == label }?.let(onSortSelected)
            },
        )
        ModeHeader(
            label = stringResource(viewMode.labelRes),
            modifier = Modifier.width(102.dp),
            options = FolderViewMode.entries.map { stringResource(it.labelRes) },
            onOptionSelected = { label ->
                FolderViewMode.entries.firstOrNull { context.getString(it.labelRes) == label }?.let(onViewModeSelected)
            },
        )
    }
}

@Composable
private fun FolderTreeBreadcrumb(
    treePath: List<String>,
    onTreePathChange: (List<String>) -> Unit,
    modifier: Modifier = Modifier,
) {
    val root = treePath.firstOrNull() ?: return
    val childPath = treePath.drop(1)
    val childPathListState = rememberLazyListState()
    val inactiveColor = MaterialTheme.colorScheme.onSurfaceVariant
    val activeColor = MaterialTheme.colorScheme.primary

    LaunchedEffect(treePath) {
        if (childPath.isNotEmpty()) {
            childPathListState.animateScrollToItem(childPath.lastIndex)
        }
    }

    Row(
        modifier = modifier.padding(bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = root,
            color = if (childPath.isEmpty()) activeColor else inactiveColor,
            fontSize = 15.sp,
            fontWeight = if (childPath.isEmpty()) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier =
                Modifier
                    .clickable { onTreePathChange(emptyList()) }
                    .padding(vertical = 6.dp),
        )
        if (childPath.isNotEmpty()) {
            Icon(
                Icons.Default.ChevronRight,
                contentDescription = null,
                tint = inactiveColor,
                modifier =
                    Modifier
                        .padding(horizontal = 4.dp)
                        .size(18.dp),
            )
            LazyRow(
                state = childPathListState,
                modifier = Modifier.weight(1f),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                itemsIndexed(childPath, key = { index, name -> "$index-$name" }) { index, name ->
                    val isActive = index == childPath.lastIndex
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = name,
                            color = if (isActive) activeColor else inactiveColor,
                            fontSize = 15.sp,
                            fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier =
                                Modifier
                                    .clickable { onTreePathChange(treePath.take(index + 2)) }
                                    .padding(vertical = 6.dp),
                        )
                        if (!isActive) {
                            Icon(
                                Icons.Default.ChevronRight,
                                contentDescription = null,
                                tint = inactiveColor,
                                modifier =
                                    Modifier
                                        .padding(horizontal = 4.dp)
                                        .size(18.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun FolderDetailScreen(
    folder: FolderGroup,
    favorites: Set<Long>,
    onBack: () -> Unit,
    onSettings: () -> Unit,
    onSearch: () -> Unit,
    onTrackClick: (Track, List<Track>) -> Unit,
    currentTrackId: Long?,
    onTrackMenu: (Track) -> Unit,
    onToggleFavorite: (Long) -> Unit,
    isFavorite: Boolean,
    onToggleFolderFavorite: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val headerHazeState = rememberHazeState()
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 180f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "folder-header-haze",
    )
    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .hazeEffect(state = headerHazeState, style = navigationHazeStyle(headerHazeProgress))
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Default.ArrowBack, contentDescription = stringResource(R.string.back), tint = MaterialTheme.colorScheme.primary)
            }
            Text(
                text = folder.name,
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.primary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            IconButton(onClick = onToggleFolderFavorite) {
                Icon(
                    if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                    contentDescription = stringResource(R.string.favorite_folder),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            IconButton(onClick = onSearch) {
                Icon(Icons.Default.Search, contentDescription = stringResource(R.string.search), tint = MaterialTheme.colorScheme.primary)
            }
            IconButton(onClick = onSettings) {
                Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu), tint = MaterialTheme.colorScheme.primary)
            }
        }
        IndexedListWithRail(listState = listState, topPadding = 0.dp) {
            item {
                DetailSortHeader(
                    label = stringResource(R.string.name),
                    onShuffle = { folder.tracks.firstOrNull()?.let { onTrackClick(it, folder.tracks) } },
                    onPlay = { folder.tracks.firstOrNull()?.let { onTrackClick(it, folder.tracks) } },
                )
            }
            items(folder.tracks, key = { it.id }) { track ->
                TrackRow(
                    track = track,
                    onClick = { onTrackClick(track, folder.tracks) },
                    currentTrackId = currentTrackId,
                    onMenuClick = { onTrackMenu(track) },
                )
            }
            if (folder.tracks.isEmpty()) item { EmptyInline(stringResource(R.string.no_tracks_found)) }
        }
    }
}

@Composable
private fun IndexedListWithRail(
    listState: LazyListState,
    topPadding: Dp = 14.dp,
    alphabetIndexes: List<AlphabetIndex> = emptyList(),
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    val coroutineScope = rememberCoroutineScope()
    val showAlphabetRail = alphabetIndexes.isNotEmpty()
    BoxWithConstraints {
        val railTopPadding = topPadding + 16.dp
        val railBottomPadding = MINI_PLAYER_RESERVED_BOTTOM
        val railHeight = (maxHeight - railTopPadding - railBottomPadding).coerceAtLeast(180.dp)
        RoundedPanelList(
            listState = listState,
            topPadding = topPadding,
            showAlphabetRail = showAlphabetRail,
            content = content,
        )
        if (showAlphabetRail) {
            AlphabetRail(
                indexes = alphabetIndexes,
                railHeight = railHeight,
                onIndexSelected = { index ->
                    coroutineScope.launch {
                        listState.scrollToItem(index.position)
                    }
                },
                modifier =
                    Modifier
                        .padding(top = railTopPadding)
                        .align(Alignment.TopEnd),
            )
        }
    }
}

@Composable
private fun RoundedPanelList(
    listState: LazyListState,
    topPadding: Dp = 14.dp,
    showAlphabetRail: Boolean = false,
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    LazyColumn(
        state = listState,
        modifier =
            Modifier
                .fillMaxSize()
                .padding(top = topPadding)
                .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                .background(tabContentContainerColor()),
        contentPadding =
            PaddingValues(
                start = 12.dp,
                top = 14.dp,
                end = if (showAlphabetRail) 46.dp else 12.dp,
                bottom = MINI_PLAYER_RESERVED_BOTTOM,
            ),
        content = content,
    )
}

@Composable
private fun RoundedGridPanel(
    state: LazyGridState = rememberLazyGridState(),
    bottomPadding: Dp = MINI_PLAYER_RESERVED_BOTTOM,
    content: LazyGridScope.() -> Unit,
) {
    LazyVerticalGrid(
        state = state,
        columns = GridCells.Fixed(2),
        modifier =
            Modifier
                .fillMaxSize()
                .padding(top = 14.dp)
                .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                .background(tabContentContainerColor()),
        contentPadding = PaddingValues(start = 20.dp, top = 14.dp, end = 20.dp, bottom = bottomPadding),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        content = content,
    )
}

@Composable
private fun SortHeader(
    label: String,
    modifier: Modifier = Modifier,
    options: List<String> = emptyList(),
    onOptionSelected: (String) -> Unit = {},
) {
    var expanded by remember { mutableStateOf(false) }
    Box(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(bottom = 14.dp),
    ) {
        Row(
            modifier =
                Modifier
                    .clickable(enabled = options.isNotEmpty()) { expanded = true }
                    .padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(Icons.Default.Sort, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant, fontWeight = FontWeight.Bold, fontSize = 16.sp)
            if (options.isNotEmpty()) {
                Icon(
                    Icons.Default.ArrowDropDown,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        BouncyDropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
        ) {
            options.forEach { option ->
                BouncyDropdownMenuItem(
                    text = {
                        Text(
                            option,
                            fontWeight = if (option == label) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    },
                    onClick = {
                        expanded = false
                        onOptionSelected(option)
                    },
                )
            }
        }
    }
}

@Composable
private fun ModeHeader(
    label: String,
    modifier: Modifier = Modifier,
    options: List<String> = emptyList(),
    onOptionSelected: (String) -> Unit = {},
) {
    var expanded by remember { mutableStateOf(false) }
    Box(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(bottom = 14.dp),
    ) {
        Row(
            modifier =
                Modifier
                    .clickable(enabled = options.isNotEmpty()) { expanded = true }
                    .padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (options.isNotEmpty()) {
                Icon(
                    Icons.Default.ArrowDropDown,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        }
        BouncyDropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
        ) {
            options.forEach { option ->
                BouncyDropdownMenuItem(
                    text = {
                        Text(
                            option,
                            fontWeight = if (option == label) FontWeight.SemiBold else FontWeight.Normal,
                        )
                    },
                    onClick = {
                        expanded = false
                        onOptionSelected(option)
                    },
                )
            }
        }
    }
}

@Composable
private fun DetailSortHeader(
    label: String,
    onShuffle: () -> Unit,
    onPlay: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(bottom = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.Default.Sort, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(
            label,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontWeight = FontWeight.Bold,
            fontSize = 16.sp,
            modifier = Modifier.weight(1f),
        )
        Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceVariant) {
            IconButton(onClick = onShuffle, modifier = Modifier.size(42.dp)) {
                Icon(Icons.Default.Shuffle, contentDescription = stringResource(R.string.shuffle))
            }
        }
        Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceVariant) {
            IconButton(onClick = onPlay, modifier = Modifier.size(42.dp)) {
                Icon(Icons.Default.PlayArrow, contentDescription = stringResource(R.string.play))
            }
        }
    }
}

@Composable
private fun ArtistTrackRow(
    track: Track,
    isCurrent: Boolean,
    showDivider: Boolean,
    onClick: () -> Unit,
    onMenuClick: () -> Unit,
) {
    Column {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(
                        if (isCurrent) {
                            MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)
                        } else {
                            Color.Transparent
                        },
                    )
                    .clickable(onClick = onClick)
                    .padding(horizontal = 6.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(contentAlignment = Alignment.Center) {
                AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
                if (isCurrent) {
                    Box(
                        modifier =
                            Modifier
                                .size(48.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(Color.Black.copy(alpha = 0.45f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Default.GraphicEq,
                            contentDescription = stringResource(R.string.now_playing),
                            tint = Color.White,
                            modifier = Modifier.size(22.dp),
                        )
                    }
                }
            }
            Text(
                text = track.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 16.sp,
                color = if (isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 14.dp, end = 10.dp),
            )
            Text(
                text = track.durationMs.formatDuration(),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
            )
            IconButton(onClick = onMenuClick, modifier = Modifier.size(40.dp)) {
                Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.track_menu))
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 68.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun AlbumTrackRow(
    index: Int,
    track: Track,
    showDivider: Boolean,
    onClick: () -> Unit,
    currentTrackId: Long? = null,
    onMenuClick: (() -> Unit)? = null,
) {
    val isCurrent = track.id == currentTrackId
    Column {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(
                        if (isCurrent) {
                            MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)
                        } else {
                            Color.Transparent
                        },
                    )
                    .clickable(onClick = onClick)
                    .padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (isCurrent) {
                Box(modifier = Modifier.width(34.dp), contentAlignment = Alignment.Center) {
                    Icon(
                        Icons.Default.GraphicEq,
                        contentDescription = stringResource(R.string.now_playing),
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(18.dp),
                    )
                }
            } else {
                Text(
                    text = index.toString(),
                    color = MaterialTheme.colorScheme.onSurface,
                    fontSize = 16.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.width(34.dp),
                )
            }
            Text(
                text = track.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 16.sp,
                color = if (isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 16.dp, end = 10.dp),
            )
            Text(
                text = track.durationMs.formatDuration(),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 15.sp,
                modifier = Modifier.padding(end = 8.dp),
            )
            IconButton(onClick = { onMenuClick?.invoke() }, modifier = Modifier.size(42.dp)) {
                Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.track_menu))
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 50.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

private data class AlbumTrackGroup(
    val name: String,
    val tracks: List<Track>,
    val discNumber: Int = 0,
)

private fun List<Track>.sortedForAlbumPlayback(): List<Track> = groupForAlbumDetail().flatMap { it.tracks }

private fun List<Track>.sortedForArtistPlayback(): List<Track> =
    groupBy { it.albumId }
        .values
        .sortedWith(
            compareBy<List<Track>>(
                { tracks -> tracks.mapNotNull { it.year.takeIf { year -> year > 0 } }.minOrNull() ?: Int.MAX_VALUE },
                { tracks ->
                    tracks
                        .firstOrNull()
                        ?.album
                        ?.lowercase()
                        .orEmpty()
                },
            ),
        ).flatMap { it.sortedForAlbumPlayback() }

private fun AlbumGroup.releaseYear(): Int = tracks.mapNotNull { it.year.takeIf { year -> year > 0 } }.minOrNull() ?: 0

private fun AlbumGroup.yearLabel(): String = releaseYear().takeIf { it > 0 }?.toString() ?: "${tracks.size} tracks"

private fun List<Track>.groupForAlbumDetail(sort: SubParentSort = SubParentSort.Name): List<AlbumTrackGroup> {
    if (any { it.discNumber > 0 }) {
        return groupBy { it.discNumber.takeIf { disc -> disc > 0 } ?: 1 }
            .map { (discNumber, tracks) ->
                AlbumTrackGroup(
                    name = "Disc $discNumber",
                    tracks = tracks.sortedWith(albumTrackComparator()),
                    discNumber = discNumber,
                )
            }.sortedBy { it.discNumber }
    }
    return groupBy { it.folder.ifBlank { "Unknown folder" } }
        .map { (folder, tracks) ->
            AlbumTrackGroup(
                name = folder.displayFolderName(),
                tracks = tracks.sortedWith(albumTrackComparator()),
            )
        }.sortedWith { first, second ->
            when (sort) {
                SubParentSort.Name -> {
                    first.name.compareNaturally(second.name)
                }

                SubParentSort.DateAdded -> {
                    (second.tracks.maxOfOrNull { it.dateAddedMs } ?: 0L)
                        .compareTo(first.tracks.maxOfOrNull { it.dateAddedMs } ?: 0L)
                        .takeIf { it != 0 }
                        ?: first.name.compareNaturally(second.name)
                }
            }
        }
}

private fun albumTrackComparator(): Comparator<Track> =
    Comparator { first, second ->
        val firstDisc = first.discNumber.takeIf { it > 0 }
        val secondDisc = second.discNumber.takeIf { it > 0 }
        val firstNumber = first.trackNumber.takeIf { it > 0 }
        val secondNumber = second.trackNumber.takeIf { it > 0 }
        when {
            firstDisc != null && secondDisc != null && firstDisc != secondDisc -> firstDisc.compareTo(secondDisc)
            firstDisc != null && secondDisc == null -> -1
            firstDisc == null && secondDisc != null -> 1
            firstNumber != null && secondNumber != null && firstNumber != secondNumber -> firstNumber.compareTo(secondNumber)
            firstNumber != null && secondNumber == null -> -1
            firstNumber == null && secondNumber != null -> 1
            else -> first.title.compareTo(second.title, ignoreCase = true)
        }
    }

private fun String.displayFolderName(): String = substringAfterLast('/').ifBlank { this }

private fun LazyListState.albumDetailScrollY(): Int = firstVisibleItemIndex * 100_000 + firstVisibleItemScrollOffset

private fun LazyListState.centeredTabIndex(tabCount: Int): Int {
    if (tabCount <= 0) return 0
    val center = (layoutInfo.viewportStartOffset + layoutInfo.viewportEndOffset) / 2
    return layoutInfo.visibleItemsInfo
        .minByOrNull { item -> abs((item.offset + item.size / 2) - center) }
        ?.index
        ?.coerceIn(0, tabCount - 1)
        ?: firstVisibleItemIndex.coerceIn(0, tabCount - 1)
}

private fun albumSharedKey(albumId: Long): String = "album-art-$albumId"

// Shimmer/Skeleton loading effect
@Composable
private fun rememberShimmerBrush(): Brush {
    val shimmerColors =
        listOf(
            MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.6f),
            MaterialTheme.colorScheme.surfaceContainer.copy(alpha = 0.2f),
            MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.6f),
        )
    val transition = rememberInfiniteTransition(label = "shimmer")
    val translateAnim by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1000f,
        animationSpec =
            infiniteRepeatable(
                animation = tween(1200, easing = LinearEasing),
            ),
        label = "shimmer-translate",
    )
    return Brush.linearGradient(
        colors = shimmerColors,
        start = Offset(translateAnim - 200f, translateAnim - 200f),
        end = Offset(translateAnim, translateAnim),
    )
}

@Composable
private fun ShimmerBox(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 8.dp,
) {
    val brush = rememberShimmerBrush()
    Box(
        modifier =
            modifier
                .clip(RoundedCornerShape(cornerRadius))
                .background(brush),
    )
}

@Composable
private fun ShimmerCard(modifier: Modifier = Modifier) {
    Column(modifier = modifier.width(150.dp)) {
        ShimmerBox(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(1f),
            cornerRadius = 14.dp,
        )
        Spacer(modifier = Modifier.height(8.dp))
        ShimmerBox(
            modifier =
                Modifier
                    .height(14.dp)
                    .fillMaxWidth(0.8f),
        )
        Spacer(modifier = Modifier.height(4.dp))
        ShimmerBox(
            modifier =
                Modifier
                    .height(10.dp)
                    .fillMaxWidth(0.5f),
        )
    }
}

@Composable
private fun ShimmerSongCard(modifier: Modifier = Modifier) {
    Row(modifier = modifier) {
        ShimmerBox(
            modifier = Modifier.size(56.dp),
            cornerRadius = 8.dp,
        )
        Column(
            modifier =
                Modifier
                    .weight(1f)
                    .padding(start = 12.dp),
            verticalArrangement = Arrangement.Center,
        ) {
            ShimmerBox(
                modifier =
                    Modifier
                        .height(14.dp)
                        .fillMaxWidth(0.7f),
            )
            Spacer(modifier = Modifier.height(6.dp))
            ShimmerBox(
                modifier =
                    Modifier
                        .height(12.dp)
                        .fillMaxWidth(0.5f),
            )
        }
    }
}

@Composable
private fun ShimmerRow(count: Int = 5) {
    LazyRow(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        items(count) {
            ShimmerCard()
        }
    }
}

@Composable
private fun YouTubeHomeShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        // Header shimmer
        ShimmerBox(
            modifier =
                Modifier
                    .height(28.dp)
                    .fillMaxWidth(0.4f),
        )
        // Quick picks shimmer
        ShimmerRow(count = 5)
        // Section shimmer
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.3f),
        )
        ShimmerRow(count = 5)
        // Another section
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.25f),
        )
        ShimmerRow(count = 5)
    }
}

@Composable
private fun LibraryShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        // Section shimmer
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.3f),
        )
        ShimmerRow(count = 4)
        // Another section
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.25f),
        )
        ShimmerRow(count = 4)
    }
}

@Composable
private fun SearchShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        repeat(6) {
            ShimmerSongCard()
        }
    }
}

@Composable
private fun rememberSortPreferences(): MusicPreferences {
    val context = LocalContext.current
    return remember(context) { MusicPreferences(context) }
}

private inline fun <reified T> MusicPreferences.loadEnumSort(
    key: String,
    defaultValue: T,
    entries: List<T>,
): T where T : Enum<T> {
    val saved = loadSort(key, defaultValue.name)
    return entries.firstOrNull { it.name == saved } ?: defaultValue
}

private fun List<Track>.sortedBy(sort: TrackSort): List<Track> =
    when (sort) {
        TrackSort.Name -> {
            sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.title })
        }

        TrackSort.DateAdded -> {
            sortedWith(compareByDescending<Track> { it.dateAddedMs }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.title })
        }

        TrackSort.Artist -> {
            sortedWith(
                compareBy<Track, String>(String.CASE_INSENSITIVE_ORDER) { it.artist }
                    .thenBy(String.CASE_INSENSITIVE_ORDER) { it.title },
            )
        }
    }

private fun List<AlbumGroup>.sortedBy(sort: AlbumSort): List<AlbumGroup> =
    when (sort) {
        AlbumSort.Release -> {
            sortedWith(
                compareBy<AlbumGroup>({
                    it.releaseYear().takeIf { year ->
                        year > 0
                    } ?: Int.MAX_VALUE
                }, { it.title.lowercase() }),
            )
        }

        AlbumSort.Name -> {
            sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.title })
        }

        AlbumSort.Artist -> {
            sortedWith(
                compareBy<AlbumGroup, String>(String.CASE_INSENSITIVE_ORDER) { it.artist }
                    .thenBy(String.CASE_INSENSITIVE_ORDER) { it.title },
            )
        }
    }

private fun List<ArtistGroup>.sortedBy(sort: ArtistSort): List<ArtistGroup> =
    when (sort) {
        ArtistSort.Name -> {
            sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        }

        ArtistSort.DateAdded -> {
            sortedWith(
                compareByDescending<ArtistGroup> {
                    it.tracks.maxOfOrNull(Track::dateAddedMs) ?: 0L
                }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.name },
            )
        }
    }

private fun List<FolderGroup>.sortedBy(sort: FolderSort): List<FolderGroup> =
    when (sort) {
        FolderSort.Name -> {
            sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        }

        FolderSort.DateAdded -> {
            sortedWith(
                compareByDescending<FolderGroup> {
                    it.tracks.maxOfOrNull(Track::dateAddedMs) ?: 0L
                }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.name },
            )
        }
    }

private fun List<FolderGroup>.toFolderTreeEntries(): List<FolderTreeEntry> = mapNotNull { folder -> folder.toFolderTreeEntry() }

private fun FolderGroup.toFolderTreeEntry(): FolderTreeEntry? {
    val normalizedPath = path.replace('\\', '/').trim()
    if (normalizedPath.isBlank()) return null
    val trimmed = normalizedPath.trim('/')
    val parts = trimmed.split('/').filter { it.isNotBlank() }
    if (parts.isEmpty()) {
        return FolderTreeEntry(
            root = FOLDER_TREE_INTERNAL,
            segments = listOf(name),
            folder = this,
        )
    }

    val lowerPath = normalizedPath.lowercase()
    val root: String
    val segments: List<String>
    when {
        lowerPath.startsWith("/storage/emulated/0") -> {
            root = FOLDER_TREE_INTERNAL
            segments = normalizedPath.removePrefixIgnoreCase("/storage/emulated/0").pathSegmentsOrName(name)
        }

        lowerPath.startsWith("/sdcard") -> {
            root = FOLDER_TREE_INTERNAL
            segments = normalizedPath.removePrefixIgnoreCase("/sdcard").pathSegmentsOrName(name)
        }

        parts.size >= 2 && parts[0].equals("storage", ignoreCase = true) && parts[1].isPortableStorageId() -> {
            root = FOLDER_TREE_MICRO_SD
            segments = parts.drop(2).ifEmpty { listOf(name) }
        }

        parts.firstOrNull()?.equals("storage", ignoreCase = true) == true ||
            parts.firstOrNull()?.equals("mnt", ignoreCase = true) == true -> {
            root = FOLDER_TREE_EXTERNAL
            segments = parts.drop(1).ifEmpty { listOf(name) }
        }

        else -> {
            root = FOLDER_TREE_INTERNAL
            segments = parts
        }
    }

    return FolderTreeEntry(
        root = root,
        segments = segments.filter { it.isNotBlank() },
        folder = this,
    )
}

private fun List<FolderTreeEntry>.nodesAt(
    treePath: List<String>,
    sort: FolderSort,
): List<FolderTreeNode> {
    if (treePath.isEmpty()) {
        return FOLDER_TREE_ROOT_ORDER.mapNotNull { root ->
            val rootEntries = filter { it.root == root }
            if (rootEntries.isEmpty()) {
                null
            } else {
                val tracks = rootEntries.flatMap { it.folder.tracks }.distinctBy { it.id }
                FolderTreeNode(
                    key = root,
                    name = root,
                    subtitle = "${rootEntries.size} folders | ${tracks.size} tracks",
                    tracks = tracks,
                )
            }
        }
    }

    val root = treePath.first()
    val currentSegments = treePath.drop(1)
    val matching =
        filter {
            it.root == root && it.segments.startsWithSegments(currentSegments)
        }
    val childGroups =
        matching
            .filter { it.segments.size > currentSegments.size }
            .groupBy { it.segments[currentSegments.size] }
    return childGroups
        .map { (name, childEntries) ->
            val childSegments = currentSegments + name
            val tracks = childEntries.flatMap { it.folder.tracks }.distinctBy { it.id }
            val directTracks =
                matching
                    .filter { it.segments.equalsSegments(childSegments) }
                    .flatMap { it.folder.tracks }
                    .distinctBy { it.id }
            val childFolderCount =
                matching
                    .filter { it.segments.startsWithSegments(childSegments) && it.segments.size > childSegments.size }
                    .map { it.segments[childSegments.size] }
                    .distinctBy { it.lowercase() }
                    .size
            FolderTreeNode(
                key = (treePath + name).joinToString("/"),
                name = name,
                subtitle = "$childFolderCount folders | ${directTracks.size} tracks",
                tracks = tracks,
            )
        }.sortedTreeNodesBy(sort)
}

private fun List<FolderTreeEntry>.containsTreePath(treePath: List<String>): Boolean {
    if (treePath.isEmpty()) return true
    val root = treePath.first()
    if (root !in FOLDER_TREE_ROOT_ORDER) return false
    val segments = treePath.drop(1)
    if (segments.isEmpty()) return any { it.root == root }
    return any { it.root == root && it.segments.startsWithSegments(segments) }
}

private fun List<FolderTreeEntry>.tracksAt(treePath: List<String>): List<Track> {
    if (treePath.isEmpty()) return emptyList()
    val root = treePath.first()
    val currentSegments = treePath.drop(1)
    return filter {
        it.root == root && it.segments.equalsSegments(currentSegments)
    }.flatMap { it.folder.tracks }
        .distinctBy { it.id }
        .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.title })
}

private fun List<FolderTreeNode>.sortedTreeNodesBy(sort: FolderSort): List<FolderTreeNode> =
    when (sort) {
        FolderSort.Name -> {
            sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        }

        FolderSort.DateAdded -> {
            sortedWith(
                compareByDescending<FolderTreeNode> {
                    it.tracks.maxOfOrNull(Track::dateAddedMs) ?: 0L
                }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.name },
            )
        }
    }

private fun List<String>.startsWithSegments(prefix: List<String>): Boolean =
    size >= prefix.size && prefix.indices.all { index -> this[index].equals(prefix[index], ignoreCase = true) }

private fun List<String>.equalsSegments(other: List<String>): Boolean = size == other.size && startsWithSegments(other)

private fun String.pathSegmentsOrName(fallbackName: String): List<String> =
    trim('/')
        .split('/')
        .filter { it.isNotBlank() }
        .ifEmpty { listOf(fallbackName) }

private fun String.removePrefixIgnoreCase(prefix: String): String =
    if (startsWith(prefix, ignoreCase = true)) substring(prefix.length) else this

private fun String.isPortableStorageId(): Boolean = matches(Regex("[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}"))

private fun <T> List<T>.alphabetIndexes(
    positionOffset: Int,
    label: (T) -> String,
): List<AlphabetIndex> {
    val indexes = mutableListOf<AlphabetIndex>()
    var lastLetter: Char? = null
    forEachIndexed { index, item ->
        val letter = label(item).firstAlphabetLetterOrNull() ?: return@forEachIndexed
        if (letter != lastLetter) {
            indexes += AlphabetIndex(letter = letter, position = index + positionOffset)
            lastLetter = letter
        }
    }
    return indexes
}

private fun String.firstAlphabetLetterOrNull(): Char? =
    trim()
        .firstOrNull { it.isLetter() }
        ?.uppercaseChar()
        ?.takeIf { it in 'A'..'Z' }

private fun String.compareNaturally(other: String): Int {
    val firstParts = Regex("\\d+|\\D+").findAll(lowercase()).map { it.value }.toList()
    val secondParts = Regex("\\d+|\\D+").findAll(other.lowercase()).map { it.value }.toList()
    val maxSize = minOf(firstParts.size, secondParts.size)
    repeat(maxSize) { index ->
        val first = firstParts[index]
        val second = secondParts[index]
        val result =
            if (first.all(Char::isDigit) && second.all(Char::isDigit)) {
                first.toLongOrNull()?.compareTo(second.toLongOrNull() ?: 0L) ?: first.compareTo(second)
            } else {
                first.compareTo(second)
            }
        if (result != 0) return result
    }
    return firstParts.size.compareTo(secondParts.size)
}

@Composable
private fun AnimatedSelectionIconButton(
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val visibleState =
        remember {
            MutableTransitionState(false).apply { targetState = true }
        }
    AnimatedVisibility(
        visibleState = visibleState,
        enter = expandHorizontally(animationSpec = tween(180), expandFrom = Alignment.Start) + fadeIn(animationSpec = tween(160)),
        exit = shrinkHorizontally(animationSpec = tween(140), shrinkTowards = Alignment.Start) + fadeOut(animationSpec = tween(120)),
    ) {
        IconButton(onClick = onClick, modifier = modifier.size(42.dp)) {
            Icon(
                if (selected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                contentDescription = null,
                tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun TrackRow(
    track: Track,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
    currentTrackId: Long? = null,
    onMenuClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val isCurrent = track.id == currentTrackId
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(
                    if (isCurrent) {
                        MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)
                    } else {
                        Color.Transparent
                    },
                )
                .combinedClickable(
                    onClick = onClick,
                    onLongClick = onLongClick,
                ).padding(horizontal = 6.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(contentAlignment = Alignment.Center) {
            AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
            if (isCurrent) {
                Box(
                    modifier =
                        Modifier
                            .size(48.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.Black.copy(alpha = 0.45f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Icons.Default.GraphicEq,
                        contentDescription = stringResource(R.string.now_playing),
                        tint = Color.White,
                        modifier = Modifier.size(22.dp),
                    )
                }
            }
        }
        Column(
            modifier =
                Modifier
                    .weight(1f)
                    .padding(horizontal = 12.dp),
        ) {
            Text(
                track.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 16.sp,
                color = if (isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
            )
            Text(
                track.artist,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
            )
        }
        IconButton(onClick = { onMenuClick?.invoke() }) {
            Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.track_menu))
        }
    }
}

@Composable
private fun SelectableTrackRow(
    track: Track,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AnimatedSelectionIconButton(selected = selected, onClick = onClick)
        AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
        Column(
            modifier =
                Modifier
                    .weight(1f)
                    .padding(horizontal = 12.dp),
        ) {
            Text(track.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 16.sp)
            Text(
                track.artist,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
            )
        }
    }
}

private fun Long.formatDuration(): String {
    val totalSeconds = (coerceAtLeast(0L) / 1_000L).toInt()
    val hours = totalSeconds / 3_600
    val minutes = (totalSeconds % 3_600) / 60
    val seconds = totalSeconds % 60
    return if (hours > 0) {
        "$hours:${minutes.toString().padStart(2, '0')}:${seconds.toString().padStart(2, '0')}"
    } else {
        "$minutes:${seconds.toString().padStart(2, '0')}"
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun MediaGroupRow(
    artwork: Uri?,
    title: String,
    subtitle: String,
    folder: Boolean = false,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .combinedClickable(
                    onClick = onClick,
                    onLongClick = onLongClick,
                ).padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box {
            AlbumArt(artwork, Modifier.size(56.dp), RoundedCornerShape(13.dp))
            if (folder) {
                Icon(
                    Icons.Outlined.Folder,
                    contentDescription = null,
                    modifier =
                        Modifier
                            .align(Alignment.BottomEnd)
                            .padding(4.dp)
                            .size(18.dp),
                    tint = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
        Column(modifier = Modifier.padding(start = 14.dp)) {
            Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 16.sp)
            Text(
                subtitle,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
            )
        }
    }
}

@Composable
private fun SelectableMediaGroupRow(
    artwork: Uri?,
    title: String,
    subtitle: String,
    selected: Boolean,
    folder: Boolean = false,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AnimatedSelectionIconButton(selected = selected, onClick = onClick)
        Box {
            AlbumArt(artwork, Modifier.size(56.dp), RoundedCornerShape(13.dp))
            if (folder) {
                Icon(
                    Icons.Outlined.Folder,
                    contentDescription = null,
                    modifier =
                        Modifier
                            .align(Alignment.BottomEnd)
                            .padding(4.dp)
                            .size(18.dp),
                    tint = MaterialTheme.colorScheme.onSurface,
                )
            }
        }
        Column(modifier = Modifier.padding(start = 14.dp)) {
            Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 16.sp)
            Text(
                subtitle,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 13.sp,
            )
        }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun PlaylistTrackRow(
    track: Track,
    showDivider: Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
    currentTrackId: Long? = null,
    onMenuClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val isCurrent = track.id == currentTrackId
    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .combinedClickable(
                        onClick = onClick,
                        onLongClick = onLongClick,
                    ).padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AlbumArt(track.albumArtUri, Modifier.size(52.dp), RoundedCornerShape(12.dp))
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(horizontal = 12.dp),
            ) {
                Text(
                    track.title,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontSize = 18.sp,
                    color = if (isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    track.artist,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                )
            }
            IconButton(onClick = { onMenuClick?.invoke() }) {
                Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.track_menu))
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 66.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun EditablePlaylistTrackRow(
    track: Track,
    selected: Boolean,
    showDivider: Boolean,
    onToggle: () -> Unit,
    dragHandleModifier: Modifier,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onToggle)
                    .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AnimatedSelectionIconButton(selected = selected, onClick = onToggle)
            AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(horizontal = 12.dp),
            ) {
                Text(track.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 16.sp)
                Text(
                    track.artist,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp,
                )
            }
            Box(
                modifier = dragHandleModifier.size(40.dp),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    Icons.Default.DragIndicator,
                    contentDescription = null,
                    modifier = Modifier.size(24.dp),
                )
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 70.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun GroupEditBottomBar(
    visible: Boolean,
    selectedTracks: List<Track>,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onAddTracksToRoute: (List<Track>) -> Unit,
    onDelete: () -> Unit,
    onExit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    AnimatedVisibility(
        visible = visible,
        modifier = modifier,
        enter = slideInVertically(animationSpec = tween(220)) { it } + fadeIn(animationSpec = tween(180)),
        exit = slideOutVertically(animationSpec = tween(180)) { it } + fadeOut(animationSpec = tween(140)),
    ) {
        PlaylistEditBottomBar(
            hasSelection = selectedTracks.isNotEmpty(),
            showShare = false,
            onPlay = {
                onReplaceCurrentQueue(selectedTracks)
                onExit()
            },
            onAdd = {
                onAddTracksToRoute(selectedTracks)
                onExit()
            },
            onShare = {},
            onDelete = onDelete,
        )
    }
}

@Composable
private fun ConfirmPermanentDeleteDialog(
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.delete_permanently)) },
        text = { Text(stringResource(R.string.delete_tracks_confirm)) },
        confirmButton = {
            TextButton(onClick = onConfirm) { Text(stringResource(R.string.delete)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}

private fun shareTracks(
    context: android.content.Context,
    tracks: List<Track>,
) {
    if (tracks.isEmpty()) return
    val intent =
        Intent(Intent.ACTION_SEND_MULTIPLE).apply {
            type = "audio/*"
            putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(tracks.map { it.uri }))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    context.startActivity(Intent.createChooser(intent, null))
}

@Composable
@OptIn(ExperimentalMaterial3Api::class)
private fun TrackActionSheet(
    track: Track,
    onDismiss: () -> Unit,
    onAdd: () -> Unit,
    onDelete: () -> Unit,
    onShare: () -> Unit,
    onAlbum: () -> Unit,
    onArtist: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(start = 20.dp, end = 20.dp, bottom = 18.dp),
        ) {
            Text(
                track.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(bottom = 12.dp),
            )
            TrackActionRow(Icons.Default.Add, stringResource(R.string.add_to), onAdd)
            TrackActionRow(Icons.Default.Delete, stringResource(R.string.delete), onDelete)
            TrackActionRow(Icons.Default.Share, stringResource(R.string.share), onShare)
            TrackActionRow(Icons.Default.LibraryMusic, stringResource(R.string.album), onAlbum)
            TrackActionRow(Icons.Default.MusicNote, stringResource(R.string.artist), onArtist)
        }
    }
}

@Composable
private fun TrackActionRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    onClick: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
        Text(label, fontSize = 16.sp, modifier = Modifier.padding(start = 18.dp))
    }
}

@Composable
private fun PlaylistEditBottomBar(
    hasSelection: Boolean,
    showShare: Boolean = true,
    showRename: Boolean = false,
    renameEnabled: Boolean = hasSelection,
    deleteEnabled: Boolean = hasSelection,
    onPlay: () -> Unit,
    onAdd: () -> Unit,
    onShare: () -> Unit,
    onDelete: () -> Unit,
    onRename: () -> Unit = {},
) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(topStart = 26.dp, topEnd = 26.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        tonalElevation = 6.dp,
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceEvenly,
            ) {
                EditActionSlot(true, Icons.Default.PlayArrow, stringResource(R.string.play), hasSelection, onPlay)
                EditActionSlot(true, Icons.Default.Add, stringResource(R.string.add), hasSelection, onAdd)
                EditActionSlot(showShare, Icons.Default.Share, stringResource(R.string.share), hasSelection, onShare)
                EditActionSlot(
                    true,
                    Icons.Default.Delete,
                    stringResource(R.string.delete),
                    deleteEnabled,
                    onDelete,
                )
                EditActionSlot(
                    showRename,
                    Icons.Default.Edit,
                    stringResource(R.string.rename),
                    renameEnabled,
                    onRename,
                )
            }
        }
    }
}

@Composable
private fun RowScope.EditActionSlot(
    visible: Boolean,
    icon: ImageVector,
    label: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    if (visible) {
        EditActionButton(
            icon = icon,
            label = label,
            enabled = enabled,
            onClick = onClick,
        )
    }
}

@Composable
private fun EditActionButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(
            modifier =
                Modifier
                    .clip(RoundedCornerShape(14.dp))
                    .clickable(enabled = enabled, onClick = onClick)
                    .padding(vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(
                icon,
                contentDescription = label,
                tint = if (enabled) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f),
                modifier =
                    Modifier
                        .size(22.dp),
            )
        }
        Text(
            text = label,
            maxLines = 1,
            softWrap = false,
            overflow = TextOverflow.Ellipsis,
            fontSize = 11.sp,
        )
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun PlaylistRowWithDivider(
    playlist: PlaylistGroup,
    showDivider: Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        PlaylistRow(
            playlist = playlist,
            onClick = onClick,
            onLongClick = onLongClick,
        )
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 68.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
@OptIn(ExperimentalFoundationApi::class)
private fun PlaylistRow(
    playlist: PlaylistGroup,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .combinedClickable(
                    onClick = onClick,
                    onLongClick = onLongClick,
                ).padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AlbumArt(playlist.artwork, Modifier.size(56.dp), RoundedCornerShape(13.dp))
        Column(
            modifier =
                Modifier
                    .weight(1f)
                    .padding(start = 14.dp),
        ) {
            Text(playlist.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 19.sp)
            Text(
                "${playlist.tracks.size} tracks",
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
            )
        }
    }
}

@Composable
private fun EditablePlaylistRowWithDivider(
    playlist: PlaylistGroup,
    selected: Boolean,
    showDivider: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onToggle)
                    .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AnimatedSelectionIconButton(selected = selected, onClick = onToggle)
            AlbumArt(playlist.artwork, Modifier.size(52.dp), RoundedCornerShape(13.dp))
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 14.dp),
            ) {
                Text(playlist.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 18.sp)
                Text(
                    stringResource(R.string.tracks_count, playlist.tracks.size),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 14.sp,
                )
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 108.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun FavoriteGridCard(
    card: FavoriteCardItem,
    selectionVisible: Boolean = false,
    selected: Boolean = false,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Box(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(1f)
                    .clip(RoundedCornerShape(18.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant),
            contentAlignment = Alignment.BottomStart,
        ) {
            AlbumArt(card.artwork, Modifier.fillMaxSize(), RoundedCornerShape(18.dp))
            Box(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.28f)),
            )
            Column(modifier = Modifier.padding(12.dp)) {
                Text(
                    text = card.type.replaceFirstChar { it.uppercase() },
                    color = Color.White.copy(alpha = 0.78f),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                )
                Text(
                    text = card.title,
                    color = Color.White,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            androidx.compose.animation.AnimatedVisibility(
                visible = selectionVisible,
                modifier =
                    Modifier
                        .align(Alignment.TopEnd)
                        .padding(8.dp),
                enter = fadeIn(animationSpec = tween(160)) + expandHorizontally(animationSpec = tween(180), expandFrom = Alignment.End),
                exit = fadeOut(animationSpec = tween(120)) + shrinkHorizontally(animationSpec = tween(140), shrinkTowards = Alignment.End),
            ) {
                Surface(shape = CircleShape, color = Color.Black.copy(alpha = 0.38f)) {
                    Icon(
                        if (selected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                        contentDescription = null,
                        tint = Color.White,
                        modifier =
                            Modifier
                                .padding(4.dp)
                                .size(22.dp),
                    )
                }
            }
        }
        Text(card.title, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp), fontSize = 16.sp)
        Text(
            card.subtitle,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 13.sp,
        )
    }
}

@Composable
private fun ArtworkCard(
    title: String,
    subtitle: String,
    artwork: Uri?,
    selectionVisible: Boolean = false,
    selected: Boolean = false,
    modifier: Modifier = Modifier,
    artworkModifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Box(
            modifier =
                artworkModifier
                    .fillMaxWidth()
                    .aspectRatio(1f)
                    .clip(RoundedCornerShape(18.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant),
            contentAlignment = Alignment.Center,
        ) {
            AlbumArt(artwork, Modifier.fillMaxSize(), RoundedCornerShape(18.dp))
            if (title.contains("Favorite", ignoreCase = true)) {
                Box(
                    modifier =
                        Modifier
                            .fillMaxSize()
                            .background(Color.Black.copy(alpha = 0.28f)),
                )
                Text(title, color = Color.White, fontSize = 20.sp, textAlign = TextAlign.Center)
            }
            androidx.compose.animation.AnimatedVisibility(
                visible = selectionVisible,
                modifier =
                    Modifier
                        .align(Alignment.TopEnd)
                        .padding(8.dp),
                enter = fadeIn(animationSpec = tween(160)) + expandHorizontally(animationSpec = tween(180), expandFrom = Alignment.End),
                exit = fadeOut(animationSpec = tween(120)) + shrinkHorizontally(animationSpec = tween(140), shrinkTowards = Alignment.End),
            ) {
                Surface(
                    shape = CircleShape,
                    color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surface.copy(alpha = 0.86f),
                ) {
                    Icon(
                        if (selected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                        contentDescription = null,
                        tint = if (selected) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.primary,
                        modifier =
                            Modifier
                                .padding(4.dp)
                                .size(20.dp),
                    )
                }
            }
        }
        Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp), fontSize = 16.sp)
        Text(subtitle, maxLines = 1, overflow = TextOverflow.Ellipsis, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
    }
}

@Composable
private fun AlphabetRail(
    indexes: List<AlphabetIndex>,
    railHeight: Dp,
    onIndexSelected: (AlphabetIndex) -> Unit,
    modifier: Modifier = Modifier,
) {
    val letters = remember(indexes) { indexes.map { it.letter }.distinct() }
    val indexByLetter = remember(indexes) { indexes.associateBy { it.letter } }
    val density = LocalDensity.current
    val itemHeightPx = with(density) { (railHeight / 26).toPx() }
    var activeLetter by remember { mutableStateOf<Char?>(null) }
    var activeLetterY by remember { mutableStateOf(0f) }

    fun selectAt(y: Float) {
        val letterIndex = (y / itemHeightPx).toInt().coerceIn(0, 25)
        val letter = ('A'.code + letterIndex).toChar()
        activeLetter = letter
        activeLetterY = (letterIndex + 0.5f) * itemHeightPx
        indexByLetter[letter]?.let(onIndexSelected)
    }

    Box(modifier = modifier.padding(end = 8.dp)) {
        activeLetter?.let { letter ->
            Surface(
                modifier =
                    Modifier
                        .align(Alignment.TopEnd)
                        .offset {
                            val popupY = activeLetterY.roundToInt() - 32.dp.roundToPx()
                            IntOffset(x = -58.dp.roundToPx(), y = popupY)
                        }.size(52.dp),
                shape = RoundedCornerShape(18.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHighest.copy(alpha = 0.72f),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Text(
                        text = letter.toString(),
                        color = MaterialTheme.colorScheme.primary,
                        fontSize = 28.sp,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
        }
        Surface(
            modifier =
                Modifier
                    .align(Alignment.TopEnd)
                    .width(24.dp)
                    .height(railHeight)
                    .pointerInput(indexByLetter, railHeight) {
                        detectDragGestures(
                            onDragStart = { offset -> selectAt(offset.y) },
                            onDragEnd = { activeLetter = null },
                            onDragCancel = { activeLetter = null },
                            onDrag = { change, _ ->
                                change.consume()
                                selectAt(change.position.y)
                            },
                        )
                    },
            shape = RoundedCornerShape(16.dp),
            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.8f),
        ) {
            Column(
                modifier = Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceEvenly,
            ) {
                ('A'..'Z').forEach { letter ->
                    val enabled = letter in letters
                    Text(
                        letter.toString(),
                        fontSize = 10.sp,
                        color =
                            if (enabled) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.32f)
                            },
                        fontWeight = if (enabled) FontWeight.SemiBold else FontWeight.Normal,
                    )
                }
            }
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.72f),
        fontSize = 18.sp,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(start = 4.dp, top = 4.dp),
    )
}

@Composable
private fun SearchPanel(content: @Composable ColumnScope.() -> Unit) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(24.dp),
        color = tabContentContainerColor(),
        content = {
            Column(
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                content = content,
            )
        },
    )
}

@Composable
private fun SearchDivider() {
    HorizontalDivider(
        modifier = Modifier.padding(start = 60.dp),
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
    )
}

@Composable
private fun SearchEmpty(message: String) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(18.dp),
        color = tabContentContainerColor(),
    ) {
        Text(
            text = message,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(18.dp),
        )
    }
}

@Composable
private fun EmptyPanel(
    message: String?,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.Center,
    ) {
        OutlinedCard(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
            shape = RoundedCornerShape(28.dp),
            colors =
                CardDefaults.outlinedCardColors(
                    containerColor = tabContentContainerColor(),
                ),
            border =
                BorderStroke(
                    1.dp,
                    MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.35f),
                ),
        ) {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 28.dp, vertical = 36.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    color = MaterialTheme.colorScheme.primaryContainer,
                ) {
                    Icon(
                        imageVector = Icons.Default.LibraryMusic,
                        contentDescription = null,
                        modifier = Modifier.padding(18.dp).size(36.dp),
                        tint = MaterialTheme.colorScheme.onPrimaryContainer,
                    )
                }

                Text(
                    text = message ?: "Nothing found",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurface,
                    textAlign = TextAlign.Center,
                )

                Text(
                    text = stringResource(R.string.empty_state_subtitle),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

@Composable
private fun EmptyInline(message: String) {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(42.dp), tint = MaterialTheme.colorScheme.primary)
        Text(message, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
    }
}
AYRA_YJBXCBEGCL

mkdir -p "$(dirname app/src/main/java/me/ayra/music/ui/player/PlayerScreens.kt)"
cat > app/src/main/java/me/ayra/music/ui/player/PlayerScreens.kt <<'AYRA_PZAICCTMTB'
package me.ayra.music.ui.player

import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.AnchoredDraggableDefaults
import androidx.compose.foundation.gestures.AnchoredDraggableState
import androidx.compose.foundation.gestures.DraggableAnchors
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.anchoredDraggable
import androidx.compose.foundation.gestures.animateTo
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.DragIndicator
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.ManageSearch
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.QueueMusic
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material.icons.filled.Sort
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ElevatedCard
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import java.util.Locale
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import androidx.palette.graphics.Palette
import coil3.ImageLoader
import coil3.compose.AsyncImage
import coil3.compose.SubcomposeAsyncImage
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.toBitmap
import com.google.android.material.color.utilities.TonalPalette
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import me.ayra.music.AudioInfo
import me.ayra.music.BuildConfig
import me.ayra.music.PlayerState
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.lyrics.LrclibLyricsProvider
import me.ayra.music.lyrics.LyricsRenderer
import me.ayra.music.lyrics.LyricsRepository
import me.ayra.music.lyrics.LyricsSearchResult
import me.ayra.music.ui.components.BouncyDropdownMenu
import me.ayra.music.ui.components.BouncyDropdownMenuItem
import me.ayra.music.util.AppEvents
import me.ayra.music.util.MusicPreferences
import me.ayra.music.ytm.AudioMetadata
import me.ayra.music.ytm.YtmDownloadProgress
import me.ayra.music.ytm.YtmDownloadService
import me.ayra.music.ytm.YtmFeature
import me.ayra.music.ytm.ytmVideoId
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState
import java.util.Collections
import java.util.LinkedHashMap
import kotlin.math.roundToInt
import kotlin.math.roundToLong

data class PlayerSheetState(
    val progress: Float,
)

private enum class PlayerSheetAnchor {
    Expanded,
    Collapsed,
}

private enum class PlayerUpperContent {
    Cover,
    Lyrics,
    Playlist,
}

private enum class PlayerQueueSort {
    Custom,
    DateAdded,
    Name,
    Artist,
}

private data class MiniPlayerAccent(
    val primary: Color,
    val container: Color,
    val onContainer: Color,
    val fullscreen: Color,
    val onFullscreen: Color,
)

/**
 * Animation-related state for the player sheet.
 * Separated from UI state to reduce recomposition scope.
 */
@Stable
private class PlayerAnimationState {
    var upperContent by mutableStateOf(PlayerUpperContent.Cover)
    var expandedCoverTopPx by mutableFloatStateOf(0f)
    var expandedCoverStartPx by mutableFloatStateOf(0f)
    var expandedCoverSizePx by mutableFloatStateOf(0f)
    var coverAnchorReady by mutableStateOf(false)
}

/**
 * UI state for the player surface.
 * Separated from animation state to reduce recomposition scope.
 */
@Stable
private class PlayerUiState {
    var disableAlbumDynamicColor by mutableStateOf(false)
    var fancyPlayerEnabled by mutableStateOf(false)
    var showAudioInfo by mutableStateOf(true)
    var artworkSeedColor by mutableStateOf<Int?>(null)
    var surfaceRootCoordinates by mutableStateOf<LayoutCoordinates?>(null)
}

private data class ChannelOutputOption(
    val value: String,
    val labelRes: Int,
)

private val playerChannelOutputOptions =
    listOf(
        ChannelOutputOption("Auto", R.string.channel_output_auto),
        ChannelOutputOption("AllChannels", R.string.channel_output_all),
        ChannelOutputOption("Channel1", R.string.channel_output_1),
        ChannelOutputOption("Channel2", R.string.channel_output_2),
        ChannelOutputOption("Channel3", R.string.channel_output_3),
        ChannelOutputOption("Channel4", R.string.channel_output_4),
        ChannelOutputOption("Stereo12", R.string.channel_output_stereo12),
        ChannelOutputOption("Stereo34", R.string.channel_output_stereo34),
    )

private val artworkSeedColorCache =
    Collections.synchronizedMap(
        object : LinkedHashMap<String, Int?>(40, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Int?>): Boolean = size > 40
        },
    )

@Composable
fun AlbumArt(
    artwork: Uri?,
    modifier: Modifier,
    shape: RoundedCornerShape,
    contentScale: ContentScale = ContentScale.Crop,
    highQuality: Boolean = false,
) {
    val context = LocalContext.current
    val model =
        remember(artwork, highQuality) {
            if (artwork != null && highQuality) {
                ImageRequest
                    .Builder(context)
                    .data(artwork)
                    .size(1200)
                    .memoryCacheKey("$artwork:player-cover-hq")
                    .build()
            } else {
                artwork
            }
        }
    Box(
        modifier =
            modifier
                .clip(shape)
                .background(MaterialTheme.colorScheme.surfaceVariant),
        contentAlignment = Alignment.Center,
    ) {
        if (artwork != null) {
            SubcomposeAsyncImage(
                model = model,
                contentDescription = null,
                contentScale = contentScale,
                filterQuality = FilterQuality.High,
                modifier = Modifier.fillMaxSize(),
                loading = {
                    Icon(
                        Icons.Default.MusicNote,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier =
                            Modifier
                                .size(30.dp)
                                .padding(12.dp),
                    )
                },
                error = {
                    Icon(
                        Icons.Default.MusicNote,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier =
                            Modifier
                                .size(30.dp)
                                .padding(12.dp),
                    )
                },
            )
        } else {
            Icon(
                Icons.Default.MusicNote,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(30.dp),
            )
        }
    }
}

@OptIn(ExperimentalAnimationApi::class)
@Composable
fun PlayerSheet(
    playerState: PlayerState,
    isFavorite: Boolean,
    expandRequest: Int,
    playlistExpandRequest: Int,
    onExpandRequestConsumed: () -> Unit = {},
    onPlaylistExpandRequestConsumed: () -> Unit = {},
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onPlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    collapsedBottomPadding: Dp = 0.dp,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    var miniPlayerStyle by remember { mutableStateOf(preferences.loadMiniPlayerStyle()) }
    DisposableEffect(preferences) {
        val listener =
            android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
                miniPlayerStyle = preferences.loadMiniPlayerStyle()
            }
        preferences.registerSettingsListener(listener)
        onDispose { preferences.unregisterSettingsListener(listener) }
    }
    val density = LocalDensity.current
    val coroutineScope = rememberCoroutineScope()
    val miniPlayerHeight = 68.dp
    val animState = remember { PlayerAnimationState() }
    val draggableState =
        remember {
            AnchoredDraggableState<PlayerSheetAnchor>(
                initialValue = PlayerSheetAnchor.Collapsed,
            )
        }

    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        val floatingMiniPlayer = miniPlayerStyle != MusicPreferences.MINI_PLAYER_STYLE_FILLED
        val collapsedOffsetPx =
            with(density) {
                (maxHeight - miniPlayerHeight - collapsedBottomPadding).toPx().coerceAtLeast(0f)
            }
        val miniHorizontalPadding = if (floatingMiniPlayer) 10.dp else 0.dp
        val maxCoverSize = (maxWidth - 48.dp).coerceAtMost(maxHeight * 0.35f)

        // Update anchors whenever the collapsed offset changes (e.g., after initial layout).
        // Using LaunchedEffect ensures the anchors are set before any animation starts.
        LaunchedEffect(collapsedOffsetPx) {
            draggableState.updateAnchors(
                DraggableAnchors {
                    PlayerSheetAnchor.Expanded at 0f
                    PlayerSheetAnchor.Collapsed at collapsedOffsetPx
                },
            )
        }

        LaunchedEffect(expandRequest, collapsedOffsetPx) {
            if (expandRequest > 0) {
                animState.upperContent = PlayerUpperContent.Cover
                draggableState.animateTo(PlayerSheetAnchor.Expanded)
                onExpandRequestConsumed()
            }
        }

        LaunchedEffect(playlistExpandRequest, collapsedOffsetPx) {
            if (playlistExpandRequest > 0) {
                animState.upperContent = PlayerUpperContent.Playlist
                draggableState.animateTo(PlayerSheetAnchor.Expanded)
                onPlaylistExpandRequestConsumed()
            }
        }

        PredictiveBackHandler(enabled = draggableState.currentValue == PlayerSheetAnchor.Expanded) { backProgress ->
            if (animState.upperContent != PlayerUpperContent.Cover) {
                backProgress.collect { }
                animState.upperContent = PlayerUpperContent.Cover
            } else {
                try {
                    backProgress.collect { event ->
                        val targetOffset = collapsedOffsetPx * event.progress.coerceIn(0f, 1f)
                        val currentOffset = draggableState.offset.takeIf { !it.isNaN() } ?: 0f
                        draggableState.dispatchRawDelta(targetOffset - currentOffset)
                    }
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                } catch (_: CancellationException) {
                    draggableState.animateTo(PlayerSheetAnchor.Expanded)
                }
            }
        }

        val offsetPx = draggableState.offset.takeIf { !it.isNaN() } ?: collapsedOffsetPx
        val progress = (1f - (offsetPx / collapsedOffsetPx.coerceAtLeast(1f))).coerceIn(0f, 1f)
        val sheetState = PlayerSheetState(progress)
        val topCornerRadius = lerp(24.dp, 12.dp, progress)
        val bottomCollapsedRadius = if (floatingMiniPlayer) 24.dp else 0.dp
        val bottomCornerRadius = lerp(bottomCollapsedRadius, 12.dp, progress)
        val horizontalPadding = lerp(miniHorizontalPadding, 0.dp, progress)
        val sheetHeight = lerp(miniPlayerHeight, maxHeight, progress)

        PlayerSurface(
            sheetState = sheetState,
            playerState = playerState,
            isFavorite = isFavorite,
            animState = animState,
            miniPlayerHeight = miniPlayerHeight,
            maxCoverSize = maxCoverSize,
            onExpand = { coroutineScope.launch { draggableState.animateTo(PlayerSheetAnchor.Expanded) } },
            onMinimize = {
                if (animState.upperContent != PlayerUpperContent.Cover) {
                    animState.upperContent = PlayerUpperContent.Cover
                } else {
                    coroutineScope.launch { draggableState.animateTo(PlayerSheetAnchor.Collapsed) }
                }
            },
            onExpandPlaylist = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Playlist
                    draggableState.animateTo(PlayerSheetAnchor.Expanded)
                }
            },
            onSettings = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onSettings()
                }
            },
            onAddTo = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAddTo(track)
                }
            },
            onDeleteTrack = onDeleteTrack,
            onShareTrack = onShareTrack,
            onAlbum = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAlbum(track)
                }
            },
            onArtist = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onArtist(track)
                }
            },
            onChannelOutput = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onChannelOutput(track)
                }
            },
            onAddTracksToCurrentQueueRoute = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAddTracksToCurrentQueueRoute()
                }
            },
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onToggleFavorite = onToggleFavorite,
            onLyrics = { animState.upperContent = PlayerUpperContent.Lyrics },
            onExitUpperContent = { animState.upperContent = PlayerUpperContent.Cover },
            onSeek = onSeek,
            onShuffle = onShuffle,
            onQueueTrackClick = onQueueTrackClick,
            onPrevious = onPrevious,
            onPlayPause = onPlayPause,
            onNext = onNext,
            onRepeat = onRepeat,
            onSetSleepTimer = onSetSleepTimer,
            onCancelSleepTimer = onCancelSleepTimer,
            modifier =
                Modifier
                    .fillMaxWidth()
                    .height(sheetHeight)
                    .padding(horizontal = horizontalPadding)
                    .offsetY(offsetPx)
                    .anchoredDraggable(
                        state = draggableState,
                        orientation = Orientation.Vertical,
                        enabled = animState.upperContent == PlayerUpperContent.Cover,
                        flingBehavior =
                            AnchoredDraggableDefaults.flingBehavior(
                                state = draggableState,
                                positionalThreshold = { distance -> distance * 0.45f },
                                animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                            ),
                    ),
            shape =
                RoundedCornerShape(
                    topStart = topCornerRadius,
                    topEnd = topCornerRadius,
                    bottomStart = bottomCornerRadius,
                    bottomEnd = bottomCornerRadius,
                ),
        )
    }
}

private fun Modifier.offsetY(offsetPx: Float): Modifier =
    this.then(
        Modifier
            .padding(top = 0.dp)
            .then(
                Modifier.offset { IntOffset(0, offsetPx.roundToInt()) },
            ),
    )

@OptIn(ExperimentalAnimationApi::class)
@Composable
private fun PlayerSurface(
    sheetState: PlayerSheetState,
    playerState: PlayerState,
    isFavorite: Boolean,
    animState: PlayerAnimationState,
    miniPlayerHeight: Dp,
    maxCoverSize: Dp,
    onExpand: () -> Unit,
    onMinimize: () -> Unit,
    onExpandPlaylist: () -> Unit,
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onLyrics: () -> Unit,
    onExitUpperContent: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    modifier: Modifier,
    shape: RoundedCornerShape,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    val uiState = remember { PlayerUiState() }
    LaunchedEffect(Unit) {
        uiState.disableAlbumDynamicColor = preferences.loadDisableAlbumDynamicColor()
        uiState.fancyPlayerEnabled = preferences.loadFancyPlayerEnabled()
        uiState.showAudioInfo = preferences.loadShowAudioInfo()
    }
    DisposableEffect(preferences) {
        val listener =
            SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
                uiState.disableAlbumDynamicColor = preferences.loadDisableAlbumDynamicColor()
                uiState.fancyPlayerEnabled = preferences.loadFancyPlayerEnabled()
                uiState.showAudioInfo = preferences.loadShowAudioInfo()
            }
        preferences.registerSettingsListener(listener)
        onDispose { preferences.unregisterSettingsListener(listener) }
    }
    val darkTheme = isSystemInDarkTheme()
    val progress = sheetState.progress
    val collapsedVisible = 1f - progress
    val expandedVisible = progress
    val collapsedInteractive = collapsedVisible >= 0.5f
    val expandedInteractive = expandedVisible >= 0.5f
    val track = playerState.currentTrack
    val artwork = track?.albumArtUri
    val defaultMiniAccent =
        MiniPlayerAccent(
            primary = MaterialTheme.colorScheme.primary,
            container = MaterialTheme.colorScheme.primaryContainer,
            onContainer = MaterialTheme.colorScheme.onPrimaryContainer,
            fullscreen = MaterialTheme.colorScheme.background,
            onFullscreen = MaterialTheme.colorScheme.onSurface,
        )
    val miniAccent =
        uiState.artworkSeedColor?.takeUnless { uiState.disableAlbumDynamicColor }?.let { seed ->
            miniPlayerAccentFromSeed(seed, darkTheme)
        } ?: defaultMiniAccent
    val animatedMiniContainer by animateColorAsState(
        targetValue = miniAccent.container,
        animationSpec = tween(durationMillis = 450),
        label = "mini-container-accent",
    )
    val animatedMiniOnContainer by animateColorAsState(
        targetValue = miniAccent.onContainer,
        animationSpec = tween(durationMillis = 450),
        label = "mini-on-container-accent",
    )
    val animatedPrimary by animateColorAsState(
        targetValue = miniAccent.primary,
        animationSpec = tween(durationMillis = 450),
        label = "player-primary-accent",
    )
    val animatedFullscreen by animateColorAsState(
        targetValue = miniAccent.fullscreen,
        animationSpec = tween(durationMillis = 450),
        label = "fullscreen-accent",
    )
    val animatedOnFullscreen by animateColorAsState(
        targetValue = miniAccent.onFullscreen,
        animationSpec = tween(durationMillis = 450),
        label = "fullscreen-on-accent",
    )
    val surfaceColor =
        lerp(
            animatedMiniContainer,
            animatedFullscreen,
            progress,
        )
    val contentColor =
        lerp(
            animatedMiniOnContainer,
            animatedOnFullscreen,
            progress,
        )
    val animatedMiniAccent =
        miniAccent.copy(
            primary = animatedPrimary,
            container = animatedMiniContainer,
            onContainer = animatedMiniOnContainer,
            fullscreen = animatedFullscreen,
            onFullscreen = animatedOnFullscreen,
        )

    LaunchedEffect(track?.id, artwork, track?.uri, uiState.disableAlbumDynamicColor) {
        uiState.artworkSeedColor =
            if (uiState.disableAlbumDynamicColor) {
                null
            } else {
                track?.let { loadTrackSeedColor(context, it.albumArtUri, it.uri) }
            }
    }

    val density = LocalDensity.current
    val onCoverSlotChanged: (LayoutCoordinates) -> Unit = { coverCoordinates ->
        uiState.surfaceRootCoordinates?.let { root ->
            val relativePosition = root.localPositionOf(coverCoordinates, Offset.Zero)
            animState.expandedCoverTopPx = relativePosition.y
            animState.expandedCoverStartPx = relativePosition.x
            animState.expandedCoverSizePx = coverCoordinates.size.width.toFloat()
            animState.coverAnchorReady = true
        }
    }
    val hasMeasuredCoverSlot = animState.expandedCoverSizePx > 0f
    val expandedCoverTop = with(density) { animState.expandedCoverTopPx.toDp() }
    val expandedCoverStart = with(density) { animState.expandedCoverStartPx.toDp() }
    val expandedCoverSize =
        if (hasMeasuredCoverSlot) with(density) { animState.expandedCoverSizePx.toDp() } else maxCoverSize

    Surface(
        modifier = modifier,
        shape = shape,
        color = surfaceColor,
        contentColor = contentColor,
        tonalElevation = 4.dp,
    ) {
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .onGloballyPositioned { uiState.surfaceRootCoordinates = it },
        ) {
            if (uiState.fancyPlayerEnabled && artwork != null) {
                FancyPlayerBackground(
                    artwork = artwork,
                    tint = animatedFullscreen,
                    alpha = progress,
                    modifier = Modifier.fillMaxSize(),
                )
            }

            if (progress < 0.5f) {
                ExpandedPlayerContent(
                    maxCoverSize = maxCoverSize,
                    playerState = playerState,
                    isFavorite = isFavorite,
                    upperContent = animState.upperContent,
                    alpha = expandedVisible,
                    enabled = expandedInteractive,
                    progress = progress,
                    onMinimize = onMinimize,
                    onSettings = onSettings,
                    onAddTo = onAddTo,
                    onDeleteTrack = onDeleteTrack,
                    onShareTrack = onShareTrack,
                    onAlbum = onAlbum,
                    onArtist = onArtist,
                    onChannelOutput = onChannelOutput,
                    onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                    onReplaceCurrentQueue = onReplaceCurrentQueue,
                    onToggleFavorite = onToggleFavorite,
                    onLyrics = onLyrics,
                    onPlaylist = onExpandPlaylist,
                    onExitUpperContent = onExitUpperContent,
                    onSeek = onSeek,
                    onShuffle = onShuffle,
                    onQueueTrackClick = onQueueTrackClick,
                    onPrevious = onPrevious,
                    onPlayPause = onPlayPause,
                    onNext = onNext,
                    onRepeat = onRepeat,
                    onSetSleepTimer = onSetSleepTimer,
                    onCancelSleepTimer = onCancelSleepTimer,
                    seekAccent = animatedMiniAccent.primary,
                    onCoverSlotChanged = onCoverSlotChanged,
                    modifier = Modifier.fillMaxSize(),
                )
                CollapsedPlayerContent(
                    playerState = playerState,
                    alpha = collapsedVisible,
                    enabled = collapsedInteractive,
                    accent = animatedMiniAccent,
                    miniPlayerHeight = miniPlayerHeight,
                    onExpand = onExpand,
                    onPlayPause = onPlayPause,
                    onPrevious = onPrevious,
                    onNext = onNext,
                    onPlaylist = onExpandPlaylist,
                    modifier = Modifier.align(Alignment.TopCenter),
                )
            } else {
                CollapsedPlayerContent(
                    playerState = playerState,
                    alpha = collapsedVisible,
                    enabled = collapsedInteractive,
                    accent = animatedMiniAccent,
                    miniPlayerHeight = miniPlayerHeight,
                    onExpand = onExpand,
                    onPlayPause = onPlayPause,
                    onPrevious = onPrevious,
                    onNext = onNext,
                    onPlaylist = onExpandPlaylist,
                    modifier = Modifier.align(Alignment.TopCenter),
                )
                ExpandedPlayerContent(
                    maxCoverSize = maxCoverSize,
                    playerState = playerState,
                    isFavorite = isFavorite,
                    upperContent = animState.upperContent,
                    alpha = expandedVisible,
                    enabled = expandedInteractive,
                    progress = progress,
                    onMinimize = onMinimize,
                    onSettings = onSettings,
                    onAddTo = onAddTo,
                    onDeleteTrack = onDeleteTrack,
                    onShareTrack = onShareTrack,
                    onAlbum = onAlbum,
                    onArtist = onArtist,
                    onChannelOutput = onChannelOutput,
                    onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                    onReplaceCurrentQueue = onReplaceCurrentQueue,
                    onToggleFavorite = onToggleFavorite,
                    onLyrics = onLyrics,
                    onPlaylist = onExpandPlaylist,
                    onExitUpperContent = onExitUpperContent,
                    onSeek = onSeek,
                    onShuffle = onShuffle,
                    onQueueTrackClick = onQueueTrackClick,
                    onPrevious = onPrevious,
                    onPlayPause = onPlayPause,
                    onNext = onNext,
                    onRepeat = onRepeat,
                    onSetSleepTimer = onSetSleepTimer,
                    onCancelSleepTimer = onCancelSleepTimer,
                    seekAccent = animatedMiniAccent.primary,
                    onCoverSlotChanged = onCoverSlotChanged,
                    modifier = Modifier.fillMaxSize(),
                )
            }

            AnchoredCoverArt(
                artwork = playerState.currentTrack?.albumArtUri,
                progress = progress,
                coverAnchorReady = animState.coverAnchorReady,
                visible = animState.upperContent == PlayerUpperContent.Cover,
                miniPlayerHeight = miniPlayerHeight,
                expandedTop = expandedCoverTop,
                expandedStart = expandedCoverStart,
                expandedSize = expandedCoverSize,
                onExpand = onExpand,
                onLyrics = onLyrics,
                modifier = Modifier.align(Alignment.TopStart),
            )
        }
    }
}

@Composable
private fun FancyPlayerBackground(
    artwork: Uri,
    tint: Color,
    alpha: Float,
    modifier: Modifier = Modifier,
) {
    val visibleAlpha = alpha.coerceIn(0f, 1f)
    val context = LocalContext.current
    val request =
        remember(artwork) {
            ImageRequest
                .Builder(context)
                .data(artwork)
                .size(96)
                .build()
        }
    Box(modifier = modifier.alpha(visibleAlpha)) {
        AsyncImage(
            model = request,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier =
                Modifier
                    .fillMaxSize()
                    .blur(36.dp)
                    .alpha(0.22f),
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun CollapsedPlayerContent(
    playerState: PlayerState,
    alpha: Float,
    enabled: Boolean,
    accent: MiniPlayerAccent,
    miniPlayerHeight: Dp,
    onExpand: () -> Unit,
    onPlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onPlaylist: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .height(miniPlayerHeight)
                .clickable(enabled = enabled, onClick = onExpand)
                .padding(start = 64.dp, end = 8.dp)
                .alpha(alpha),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier =
                Modifier
                    .weight(1f),
        ) {
            Text(
                track?.title ?: "No track selected",
                modifier = Modifier.basicMarquee(),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontWeight = FontWeight.Bold,
                fontSize = 16.sp,
            )
            Text(
                track?.artist ?: "Choose music to play",
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = accent.onContainer.copy(alpha = 0.75f),
                fontSize = 11.sp,
            )
        }
        IconButton(
            onClick = onPrevious,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(20.dp))
        }
        IconButton(
            onClick = onPlayPause,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            if (playerState.isBuffering) {
                CircularProgressIndicator(
                    modifier = Modifier.size(20.dp),
                    color = accent.onContainer,
                    strokeWidth = 2.dp,
                )
            } else {
                Icon(
                    if (playerState.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                    contentDescription = "Play or pause",
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        IconButton(
            onClick = onNext,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(20.dp))
        }
        IconButton(
            onClick = onPlaylist,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.QueueMusic, contentDescription = "Queue", modifier = Modifier.size(20.dp))
        }
    }
}

private val MiniCoverSize = 46.dp

@Composable
private fun AnchoredCoverArt(
    artwork: Uri?,
    progress: Float,
    coverAnchorReady: Boolean,
    visible: Boolean,
    miniPlayerHeight: Dp,
    expandedTop: Dp,
    expandedStart: Dp,
    expandedSize: Dp,
    onExpand: () -> Unit,
    onLyrics: () -> Unit,
    modifier: Modifier = Modifier,
) {
    if (!visible) return
    if (!coverAnchorReady) return

    val size = lerp(MiniCoverSize, expandedSize, progress)
    val radius = lerp(14.dp, 34.dp, progress)
    val startX = lerp(12.dp, expandedStart, progress)
    val miniTop = (miniPlayerHeight - MiniCoverSize) / 2
    val top = lerp(miniTop, expandedTop, progress)
    val anchoredToFullscreen = progress >= 0.999f
    val contentScale = if (anchoredToFullscreen) ContentScale.Fit else ContentScale.Crop
    val coverClick = if (progress < 0.5f) onExpand else onLyrics
    val coverClickEnabled = progress < 0.5f || progress > 0.85f
    val coverInteractionSource = remember { MutableInteractionSource() }

    AlbumArt(
        artwork = artwork,
        contentScale = contentScale,
        highQuality = progress > 0.55f,
        modifier =
            modifier
                .padding(start = startX, top = top)
                .size(size)
                .clickable(
                    interactionSource = coverInteractionSource,
                    indication = null,
                    enabled = coverClickEnabled,
                    onClick = coverClick,
                ),
        shape = RoundedCornerShape(radius),
    )
}

@OptIn(ExperimentalAnimationApi::class, ExperimentalFoundationApi::class)
@Composable
private fun ExpandedPlayerContent(
    maxCoverSize: Dp,
    playerState: PlayerState,
    isFavorite: Boolean,
    upperContent: PlayerUpperContent,
    alpha: Float,
    enabled: Boolean,
    progress: Float,
    onMinimize: () -> Unit,
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onLyrics: () -> Unit,
    onPlaylist: () -> Unit,
    onExitUpperContent: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    seekAccent: Color,
    onCoverSlotChanged: (LayoutCoordinates) -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var confirmDownload by rememberSaveable { mutableStateOf(false) }
    var showDownloadProgress by rememberSaveable { mutableStateOf(false) }
    var channelDialog by rememberSaveable { mutableStateOf(false) }
    var sleepTimerDialog by rememberSaveable { mutableStateOf(false) }
    var sleepTimerCustomDialog by rememberSaveable { mutableStateOf(false) }
    var channelOutput by rememberSaveable { mutableStateOf(preferences.loadVgmChannelOutput()) }
    val isVgmstreamTrack = track?.isVgmstreamTrack() == true
    val ytmVideoId = track?.uri?.ytmVideoId()
    var downloadProgress by remember { mutableStateOf<YtmDownloadProgress?>(null) }
    var isDownloaded by remember { mutableStateOf(false) }

    DisposableEffect(ytmVideoId) {
        val observer: (YtmDownloadProgress) -> Unit = { progress ->
            if (progress.videoId == ytmVideoId) {
                downloadProgress = progress
                if (progress.state == YtmDownloadProgress.State.Completed) {
                    isDownloaded = true
                } else if (progress.state == YtmDownloadProgress.State.Cancelled || progress.state == YtmDownloadProgress.State.Failed) {
                    isDownloaded = false
                }
            }
        }
        AppEvents.ytmDownloadProgress += observer
        onDispose { AppEvents.ytmDownloadProgress -= observer }
    }

    LaunchedEffect(ytmVideoId, track?.title) {
        downloadProgress = null
        isDownloaded =
            track?.let { currentTrack ->
                withContext(Dispatchers.IO) { YtmDownloadService.isDownloaded(context, currentTrack) }
            } ?: false
        if (isDownloaded && ytmVideoId != null) {
            downloadProgress =
                YtmDownloadProgress(
                    videoId = ytmVideoId,
                    title = track?.title.orEmpty(),
                    state = YtmDownloadProgress.State.Completed,
                )
        }
    }

    if (confirmDelete && track != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.delete_permanently)) },
            text = { Text(stringResource(R.string.delete_tracks_confirm)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDelete = false
                        onDeleteTrack(track)
                    },
                ) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    if (confirmDownload && track != null) {
        AlertDialog(
            onDismissRequest = { confirmDownload = false },
            title = { Text(stringResource(R.string.download)) },
            text = { Text(stringResource(R.string.download_music_confirm)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDownload = false
                        val metadata =
                            AudioMetadata(
                                title = track.title,
                                artist = track.artist,
                                album = track.album,
                                albumArtist = track.artist,
                            )
                        val albumArtUrl = track.albumArtUri?.toString() ?: ""
                        YtmDownloadService.startDownload(context, track, metadata, albumArtUrl)
                    },
                ) {
                    Text(stringResource(R.string.download))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDownload = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    if (showDownloadProgress && downloadProgress != null) {
        val progressState = downloadProgress!!
        AlertDialog(
            onDismissRequest = { showDownloadProgress = false },
            title = { Text(stringResource(R.string.download_progress)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    LinearProgressIndicator(
                        progress = { progressState.progress.coerceIn(0f, 1f) },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text(
                        text =
                            when (progressState.state) {
                                YtmDownloadProgress.State.Running -> stringResource(R.string.downloading)
                                YtmDownloadProgress.State.Completed -> stringResource(R.string.download_complete)
                                YtmDownloadProgress.State.Cancelled -> stringResource(R.string.download_cancelled)
                                YtmDownloadProgress.State.Failed -> progressState.error ?: stringResource(R.string.download_failed)
                            },
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { showDownloadProgress = false }) {
                    Text(stringResource(R.string.done))
                }
            },
            dismissButton = {
                if (progressState.state == YtmDownloadProgress.State.Running && ytmVideoId != null) {
                    TextButton(onClick = {
                        YtmDownloadService.cancel(context, ytmVideoId)
                        showDownloadProgress = false
                    }) {
                        Text(stringResource(R.string.cancel))
                    }
                }
            },
        )
    }
    if (sleepTimerDialog) {
        SleepTimerDialog(
            remainingMs = playerState.sleepTimerRemainingMs,
            endOfTrack = playerState.sleepTimerEndOfTrack,
            onDismiss = { sleepTimerDialog = false },
            onSelectMinutes = { minutes ->
                sleepTimerDialog = false
                onSetSleepTimer(minutes)
            },
            onSelectEndOfTrack = {
                sleepTimerDialog = false
                onSetSleepTimer(0)
            },
            onCancelTimer = {
                sleepTimerDialog = false
                onCancelSleepTimer()
            },
            onCustom = {
                sleepTimerDialog = false
                sleepTimerCustomDialog = true
            },
        )
    }
    if (sleepTimerCustomDialog) {
        SleepTimerCustomDialog(
            onDismiss = { sleepTimerCustomDialog = false },
            onConfirm = { minutes ->
                sleepTimerCustomDialog = false
                onSetSleepTimer(minutes)
            },
        )
    }
    if (channelDialog) {
        PlayerChannelOutputDialog(
            selectedValue = channelOutput,
            onDismiss = { channelDialog = false },
            onSelect = {
                channelOutput = it
                preferences.saveVgmChannelOutput(it)
                channelDialog = false
            },
        )
    }

    // PlayerSurface layout: five independently sized, non-overlapping regions stacked in a
    // Column. Only Body is flexible (weight = 1f); Header/Metadata/Seekbar/Controls each take
    // their natural (wrap) height, so the whole thing adapts to any screen size, aspect ratio,
    // or system font scale instead of assuming fixed dp values.
    Column(
        modifier =
            modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.statusBars)
                .windowInsetsPadding(WindowInsets.navigationBars)
                .padding(horizontal = PlayerContentHorizontalPadding)
                .alpha(alpha),
    ) {
        AnimatedVisibility(visible = upperContent == PlayerUpperContent.Cover) {
            PlayerHeader(
                enabled = enabled,
                onMinimize = onMinimize,
                downloadSlot = {
                    if (ytmVideoId != null) {
                        Box(contentAlignment = Alignment.Center) {
                            IconButton(
                                onClick = {
                                    if (downloadProgress?.state == YtmDownloadProgress.State.Running) {
                                        showDownloadProgress = true
                                    } else if (isDownloaded) {
                                        showDownloadProgress = true
                                    } else {
                                        confirmDownload = true
                                    }
                                },
                                enabled = enabled,
                            ) {
                                Icon(
                                    if (isDownloaded) Icons.Default.CheckCircle else Icons.Default.Download,
                                    contentDescription =
                                        if (isDownloaded) {
                                            stringResource(R.string.download_complete)
                                        } else {
                                            stringResource(R.string.download)
                                        },
                                )
                            }
                            if (downloadProgress?.state == YtmDownloadProgress.State.Running) {
                                CircularProgressIndicator(
                                    progress = { downloadProgress?.progress?.coerceIn(0f, 1f) ?: 0f },
                                    strokeWidth = 2.dp,
                                    modifier = Modifier.size(36.dp),
                                )
                            }
                        }
                    }
                },
                menuSlot = {
                    Box {
                        IconButton(
                            onClick = { menuExpanded = true },
                            enabled = enabled,
                        ) { Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu)) }
                        BouncyDropdownMenu(
                            expanded = menuExpanded,
                            onDismissRequest = { menuExpanded = false },
                        ) {
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.delete)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    confirmDelete = true
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.share)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onShareTrack)
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.album)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onAlbum)
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.artist)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onArtist)
                                },
                            )
                            if (isVgmstreamTrack) {
                                BouncyDropdownMenuItem(
                                    text = { Text(stringResource(R.string.channel_output)) },
                                    onClick = {
                                        menuExpanded = false
                                        channelDialog = true
                                    },
                                )
                            }
                            BouncyDropdownMenuItem(
                                text = { Text(sleepTimerMenuLabel(playerState)) },
                                onClick = {
                                    menuExpanded = false
                                    sleepTimerDialog = true
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.settings)) },
                                onClick = {
                                    menuExpanded = false
                                    onSettings()
                                },
                            )
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth(),
            )
        }

        PlayerBody(
            maxCoverSize = maxCoverSize,
            upperContent = upperContent,
            playerState = playerState,
            enabled = enabled,
            accent = seekAccent,
            onSeek = onSeek,
            onExitUpperContent = onExitUpperContent,
            onQueueTrackClick = onQueueTrackClick,
            onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onCoverSlotChanged = onCoverSlotChanged,
            modifier =
                Modifier
                    .weight(1f)
                    .fillMaxWidth(),
        )

        AnimatedVisibility(visible = upperContent == PlayerUpperContent.Cover) {
            Column(modifier = Modifier.fillMaxWidth()) {
                PlayerMetadata(track = track, modifier = Modifier.fillMaxWidth())
                PlayerCoverActions(
                    enabled = enabled,
                    hasTrack = track != null,
                    hasQueue = playerState.queue.isNotEmpty(),
                    isFavorite = isFavorite,
                    onQueueClick = onPlaylist,
                    onToggleFavorite = onToggleFavorite,
                    onAddTo = { track?.let(onAddTo) },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }

        SeekBar(
            positionMs = playerState.positionMs,
            bufferedPositionMs = playerState.bufferedPositionMs,
            durationMs = playerState.durationMs,
            loading = ytmVideoId != null && playerState.isBuffering && playerState.positionMs <= 0L,
            enabled = enabled,
            accent = seekAccent,
            showBufferedProgress = ytmVideoId != null,
            onSeek = onSeek,
        )
        Controls(
            isPlaying = playerState.isPlaying,
            isBuffering = playerState.isBuffering,
            shuffle = playerState.shuffle,
            repeatMode = playerState.repeatMode,
            hasTrack = track != null,
            enabled = enabled,
            accent = seekAccent,
            onShuffle = onShuffle,
            onPrevious = onPrevious,
            onPlayPause = onPlayPause,
            onNext = onNext,
            onRepeat = onRepeat,
        )
    }
}

/** Shared horizontal inset for the fullscreen player's Header/Body/Metadata regions. */
private val PlayerContentHorizontalPadding = 24.dp

/** Header area: minimize button plus contextual download/menu actions. Wrap height. */
@Composable
private fun PlayerHeader(
    enabled: Boolean,
    onMinimize: () -> Unit,
    downloadSlot: @Composable () -> Unit,
    menuSlot: @Composable () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(top = 18.dp, bottom = 28.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onMinimize, enabled = enabled) {
            Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Minimize", modifier = Modifier.size(34.dp))
        }
        Spacer(Modifier.weight(1f))
        downloadSlot()
        menuSlot()
    }
}

/**
 * Body area: the only flexible region (weight = 1f from the caller), showing Cover, Lyrics,
 * or Playlist as an overlay. Uses AnimatedVisibility instead of AnimatedContent so the parent
 * size never changes and transitions don't bounce.
 *
 * In Cover mode a square slot is reserved sized from the *actual* available constraints and its
 * real position/size is reported up so the anchored cover animation can use it.
 */
@Composable
private fun PlayerBody(
    maxCoverSize: Dp,
    upperContent: PlayerUpperContent,
    playerState: PlayerState,
    enabled: Boolean,
    accent: Color,
    onSeek: (Long) -> Unit,
    onExitUpperContent: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onCoverSlotChanged: (LayoutCoordinates) -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(modifier = modifier) {
        // Cover — always present; reserved slot measures the target position for AnchoredCoverArt.
        // Use alpha instead of AnimatedVisibility so the slot never loses layout during transitions.
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .alpha(if (upperContent == PlayerUpperContent.Cover) 1f else 0f),
        ) {
            BoxWithConstraints(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                val coverSlotSize = minOf(maxWidth, maxHeight)
                Box(
                    modifier =
                        Modifier
                            .size(maxCoverSize)
                            .onGloballyPositioned(onCoverSlotChanged),
                )
            }
        }

        // Lyrics — overlay, only composed when visible
        if (upperContent == PlayerUpperContent.Lyrics) {
            LyricsContent(
                playerState = playerState,
                enabled = enabled,
                accent = accent,
                onSeek = onSeek,
                onExit = onExitUpperContent,
                modifier = Modifier.fillMaxSize(),
            )
        }

        // Playlist — overlay, only composed when visible
        if (upperContent == PlayerUpperContent.Playlist) {
            PlaylistContent(
                playerState = playerState,
                enabled = enabled,
                onExit = onExitUpperContent,
                onQueueTrackClick = onQueueTrackClick,
                onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                onReplaceCurrentQueue = onReplaceCurrentQueue,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

/** Metadata area: title / artist / audio info. Wrap height, only meaningful in Cover mode. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PlayerMetadata(
    track: Track?,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    val showAudioInfo = remember { preferences.loadShowAudioInfo() }

    Column(
        modifier = modifier.padding(top = 28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            track?.title ?: "No track selected",
            modifier = Modifier.basicMarquee(),
            fontSize = 24.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            track?.artist ?: "Choose music to play",
            fontSize = 15.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (showAudioInfo) {
            track?.audioInfo?.formatAudioInfo()?.let { info ->
                Text(
                    info,
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 4.dp),
                )
            }
        }
    }
}

/** Queue / favorite / add-to row shown alongside Metadata in Cover mode. */
@Composable
private fun PlayerCoverActions(
    enabled: Boolean,
    hasTrack: Boolean,
    hasQueue: Boolean,
    isFavorite: Boolean,
    onQueueClick: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAddTo: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .padding(top = 12.dp, bottom = 24.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        IconButton(onClick = onQueueClick, enabled = enabled && hasQueue) {
            Icon(Icons.Default.QueueMusic, contentDescription = "Queue", modifier = Modifier.size(32.dp))
        }
        IconButton(onClick = onToggleFavorite, enabled = enabled && hasTrack) {
            Icon(
                if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                contentDescription = "Favorite",
                modifier = Modifier.size(34.dp),
            )
        }
        IconButton(onClick = onAddTo, enabled = enabled && hasTrack) {
            Icon(Icons.Default.Add, contentDescription = "Add to", modifier = Modifier.size(36.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun LyricsContent(
    playerState: PlayerState,
    enabled: Boolean,
    accent: Color,
    onSeek: (Long) -> Unit,
    onExit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val lyricsProvider = remember { LrclibLyricsProvider() }
    val lyricsRepository = remember(context) { LyricsRepository(context) }
    var selectedLyrics by remember(track?.id) { mutableStateOf(playerState.lyrics) }
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var showSearchSheet by rememberSaveable { mutableStateOf(false) }
    var searchQuery by rememberSaveable(track?.id) { mutableStateOf(track?.title.orEmpty()) }
    var searchLoading by rememberSaveable { mutableStateOf(false) }
    var searchResults by remember { mutableStateOf(emptyList<LyricsSearchResult>()) }
    val visibleLyrics = selectedLyrics ?: playerState.lyrics

    LaunchedEffect(playerState.lyrics, track?.id) {
        if (selectedLyrics == null) {
            selectedLyrics = playerState.lyrics
        }
    }

    fun searchLyrics(query: String) {
        if (query.isBlank()) {
            searchResults = emptyList()
            return
        }
        searchLoading = true
        coroutineScope.launch {
            searchResults = lyricsProvider.searchResults(query)
            searchLoading = false
        }
    }

    if (showSearchSheet) {
        LyricsSearchSheet(
            query = searchQuery,
            loading = searchLoading,
            results = searchResults,
            onQueryChange = {
                searchQuery = it
            },
            onDismiss = { showSearchSheet = false },
            onResultClick = {
                selectedLyrics = it.lyrics
                showSearchSheet = false
            },
            onSearch = { searchLyrics(searchQuery) },
        )
    }

    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(top = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onExit, enabled = enabled) {
                Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Show cover", modifier = Modifier.size(34.dp))
            }
            Column(
                modifier = Modifier.weight(1f),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    track?.title ?: "No track selected",
                    modifier = Modifier.basicMarquee(),
                    fontSize = 24.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    track?.artist ?: "",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Box {
                FilledIconButton(
                    onClick = { menuExpanded = true },
                    shape = CircleShape,
                    enabled = enabled && track != null,
                ) {
                    Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu))
                }
                BouncyDropdownMenu(
                    expanded = menuExpanded,
                    onDismissRequest = { menuExpanded = false },
                ) {
                    val currentLyrics = visibleLyrics
                    val isLocalLyrics = currentLyrics?.source == LyricsRepository.LOCAL_SOURCE
                    if (currentLyrics != null) {
                        BouncyDropdownMenuItem(
                            text = {
                                Text(
                                    stringResource(
                                        if (isLocalLyrics) R.string.delete_lyric else R.string.download_lyric,
                                    ),
                                )
                            },
                            onClick = {
                                menuExpanded = false
                                val currentTrack = track ?: return@BouncyDropdownMenuItem
                                coroutineScope.launch {
                                    if (isLocalLyrics) {
                                        if (lyricsRepository.deleteLocal(currentTrack)) {
                                            selectedLyrics = null
                                        }
                                    } else if (lyricsRepository.saveLocal(currentTrack, currentLyrics)) {
                                        selectedLyrics = currentLyrics.copy(source = LyricsRepository.LOCAL_SOURCE)
                                    }
                                }
                            },
                        )
                    }
                    BouncyDropdownMenuItem(
                        text = { Text(stringResource(R.string.search_lyric)) },
                        onClick = {
                            menuExpanded = false
                            showSearchSheet = true
                            searchQuery = track?.title.orEmpty()
                            searchLyrics(searchQuery)
                        },
                    )
                }
            }
        }
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(bottom = 28.dp),
            contentAlignment = Alignment.Center,
        ) {
            when {
                playerState.lyricsLoading -> {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        CircularProgressIndicator()

                        Text(
                            text = stringResource(R.string.loading_lyric),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }

                visibleLyrics != null -> {
                    LyricsRenderer(
                        lyrics = visibleLyrics,
                        positionMs = playerState.positionMs,
                        accent = accent,
                        onTimestampClick = onSeek,
                        modifier = Modifier.fillMaxSize(),
                    )
                }

                else -> {
                    Text(stringResource(R.string.no_lyric_found), fontSize = 24.sp, color = MaterialTheme.colorScheme.onSurface)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LyricsSearchSheet(
    query: String,
    loading: Boolean,
    results: List<LyricsSearchResult>,
    onQueryChange: (String) -> Unit,
    onDismiss: () -> Unit,
    onResultClick: (LyricsSearchResult) -> Unit,
    onSearch: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 20.dp, end = 20.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column {
                Text(
                    text = stringResource(R.string.search_lyric),
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                )

                Text(
                    text = stringResource(R.string.search_lyric_description),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                OutlinedTextField(
                    value = query,
                    onValueChange = onQueryChange,
                    modifier = Modifier.weight(1f),
                    singleLine = true,
                    shape = RoundedCornerShape(28.dp),
                    placeholder = {
                        Text("Track / Artist")
                    },
                    keyboardOptions =
                        KeyboardOptions(
                            imeAction = ImeAction.Search,
                        ),
                    keyboardActions =
                        KeyboardActions(
                            onSearch = { onSearch() },
                        ),
                )

                FilledIconButton(
                    onClick = { onSearch() },
                ) {
                    Icon(Icons.Default.Search, null)
                }
            }
            when {
                loading -> {
                    Box(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .height(220.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            CircularProgressIndicator()

                            Text(
                                text = stringResource(R.string.loading_lyric),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                results.isEmpty() -> {
                    Box(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .height(220.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Icon(
                                Icons.Default.LibraryMusic,
                                null,
                                modifier = Modifier.size(64.dp),
                            )

                            Spacer(Modifier.height(16.dp))

                            Text(
                                stringResource(R.string.no_lyric_found),
                                style = MaterialTheme.typography.titleMedium,
                            )

                            Text(
                                stringResource(R.string.no_lyric_found_description),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                else -> {
                    LazyColumn(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .heightIn(max = 500.dp),
                        contentPadding = PaddingValues(vertical = 4.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        items(
                            results,
                            key = { "${it.id}-${it.title}-${it.artist}" },
                        ) { result ->
                            LyricsSearchResultRow(
                                result = result,
                                onClick = {
                                    onResultClick(result)
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LyricsSearchResultRow(
    result: LyricsSearchResult,
    onClick: () -> Unit,
) {
    ElevatedCard(
        onClick = onClick,
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                shape = CircleShape,
                color = MaterialTheme.colorScheme.primaryContainer,
                modifier = Modifier.size(52.dp),
            ) {
                Icon(
                    Icons.Default.MusicNote,
                    contentDescription = null,
                    modifier = Modifier.padding(12.dp),
                )
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text =
                        result.title.ifBlank {
                            stringResource(R.string.track)
                        },
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                Text(
                    text = result.artist,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                if (result.album.isNotBlank()) {
                    Text(
                        text = result.album,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            Column(
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (result.lyrics.lines.any { it.startMs != null }) {
                    AssistChip(
                        onClick = {},
                        enabled = false,
                        label = {
                            Text("Synced")
                        },
                    )
                }

                Surface(
                    shape = RoundedCornerShape(50),
                    color = MaterialTheme.colorScheme.secondaryContainer,
                ) {
                    Text(
                        text = formatDuration(result.durationMs),
                        modifier =
                            Modifier.padding(
                                horizontal = 10.dp,
                                vertical = 4.dp,
                            ),
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalAnimationApi::class)
@Composable
private fun PlaylistContent(
    playerState: PlayerState,
    enabled: Boolean,
    onExit: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val currentTrackId = playerState.currentTrack?.id
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var sortMenuExpanded by rememberSaveable { mutableStateOf(false) }
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedTrackIds by rememberSaveable { mutableStateOf(emptyList<Long>()) }
    var sortMode by rememberSaveable { mutableStateOf(PlayerQueueSort.Custom) }
    val sortedQueue =
        remember(playerState.queue, sortMode) {
            when (sortMode) {
                PlayerQueueSort.Custom -> {
                    playerState.queue
                }

                PlayerQueueSort.DateAdded -> {
                    playerState.queue.sortedByDescending { it.dateAddedMs }
                }

                PlayerQueueSort.Name -> {
                    playerState.queue.sortedBy { it.title.lowercase() }
                }

                PlayerQueueSort.Artist -> {
                    playerState.queue.sortedWith(
                        compareBy<Track> { it.artist.lowercase() }.thenBy { it.title.lowercase() },
                    )
                }
            }
        }
    val activeIndex = sortedQueue.indexOfFirst { it.id == currentTrackId }
    val activeCount = if (activeIndex >= 0) activeIndex + 1 else 0
    val allSelected = sortedQueue.isNotEmpty() && selectedTrackIds.size == sortedQueue.size
    val reorderableLazyListState =
        rememberReorderableLazyListState(listState) { from, to ->
            val fromIndex = from.index
            val toIndex = to.index
            if (editMode && fromIndex in sortedQueue.indices && toIndex in sortedQueue.indices && fromIndex != toIndex) {
                val reorderedQueue =
                    sortedQueue.toMutableList().apply {
                        add(toIndex, removeAt(fromIndex))
                    }
                sortMode = PlayerQueueSort.Custom
                onReplaceCurrentQueue(reorderedQueue)
            }
        }

    fun toggleTrack(track: Track) {
        selectedTrackIds =
            if (track.id in selectedTrackIds) {
                selectedTrackIds - track.id
            } else {
                selectedTrackIds + track.id
            }
    }

    fun enterEditMode(track: Track? = null) {
        editMode = true
        if (track != null && selectedTrackIds.isEmpty()) {
            selectedTrackIds = listOf(track.id)
        }
    }

    fun exitEditMode() {
        editMode = false
        selectedTrackIds = emptyList()
    }

    BackHandler(enabled = editMode) {
        exitEditMode()
    }

    LaunchedEffect(currentTrackId, sortedQueue) {
        val activeIndex = sortedQueue.indexOfFirst { it.id == currentTrackId }
        if (activeIndex >= 0) {
            listState.scrollToItem(activeIndex)
            withFrameNanos { }
            val layoutInfo = listState.layoutInfo
            val activeItem = layoutInfo.visibleItemsInfo.firstOrNull { it.index == activeIndex }
            if (activeItem != null) {
                val viewportCenter = (layoutInfo.viewportStartOffset + layoutInfo.viewportEndOffset) / 2
                val itemCenter = activeItem.offset + activeItem.size / 2
                listState.scrollBy((itemCenter - viewportCenter).toFloat())
            }
        }
    }

    LaunchedEffect(sortedQueue) {
        val visibleIds = sortedQueue.map { it.id }.toSet()
        selectedTrackIds = selectedTrackIds.filter { it in visibleIds }
        if (editMode && sortedQueue.isEmpty()) {
            exitEditMode()
        }
    }

    Column(modifier = modifier) {
        AnimatedContent(
            targetState = editMode,
            transitionSpec = { fadeIn(tween(180)) togetherWith fadeOut(tween(140)) },
            label = "playlist-edit-top-bar",
        ) { editing ->
            Row(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(top = 18.dp, bottom = 18.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (editing) {
                    IconButton(
                        onClick = {
                            selectedTrackIds =
                                if (allSelected) {
                                    emptyList()
                                } else {
                                    sortedQueue.map { it.id }
                                }
                        },
                        enabled = enabled && sortedQueue.isNotEmpty(),
                    ) {
                        Icon(
                            if (allSelected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = stringResource(if (allSelected) R.string.unselect_all else R.string.select_all),
                        )
                    }
                    Text(
                        text =
                            if (selectedTrackIds.isEmpty()) {
                                stringResource(R.string.select_track)
                            } else {
                                stringResource(R.string.selected_count_plain, selectedTrackIds.size)
                            },
                        modifier = Modifier.weight(1f),
                        textAlign = TextAlign.Center,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                    )
                    IconButton(
                        onClick = {
                            val selected = selectedTrackIds.toSet()
                            onReplaceCurrentQueue(playerState.queue.filterNot { it.id in selected })
                            exitEditMode()
                        },
                        enabled = enabled && selectedTrackIds.isNotEmpty(),
                    ) {
                        Icon(Icons.Default.Delete, contentDescription = stringResource(R.string.delete))
                    }
                } else {
                    IconButton(onClick = onExit, enabled = enabled) {
                        Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Show player", modifier = Modifier.size(34.dp))
                    }
                    Column(
                        modifier = Modifier.weight(1f),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text("Playlist", fontSize = 24.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                        Text(
                            stringResource(R.string.tracks_count, playerState.queue.size),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                        )
                    }
                    Box {
                        IconButton(onClick = { menuExpanded = true }, enabled = enabled) {
                            Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.playlist_menu))
                        }
                        BouncyDropdownMenu(
                            expanded = menuExpanded,
                            onDismissRequest = { menuExpanded = false },
                        ) {
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.add)) },
                                enabled = true,
                                onClick = {
                                    menuExpanded = false
                                    onAddTracksToCurrentQueueRoute()
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.edit)) },
                                enabled = sortedQueue.isNotEmpty(),
                                onClick = {
                                    menuExpanded = false
                                    enterEditMode()
                                },
                            )
                        }
                    }
                }
            }
        }
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box {
                TextButton(
                    onClick = { sortMenuExpanded = true },
                    enabled = enabled && !editMode,
                ) {
                    Icon(
                        Icons.Default.Sort,
                        contentDescription = null,
                        modifier = Modifier.padding(end = 12.dp),
                    )
                    Text(playerQueueSortLabel(sortMode))
                }
                BouncyDropdownMenu(
                    expanded = sortMenuExpanded,
                    onDismissRequest = { sortMenuExpanded = false },
                ) {
                    PlayerQueueSort.entries.forEach { sort ->
                        BouncyDropdownMenuItem(
                            text = { Text(playerQueueSortLabel(sort)) },
                            onClick = {
                                sortMode = sort
                                sortMenuExpanded = false
                            },
                        )
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = "$activeCount/${sortedQueue.size}",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
            )
        }
        if (sortedQueue.isEmpty()) {
            Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Text("No playlist", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 22.sp)
            }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                state = listState,
                contentPadding =
                    androidx.compose.foundation.layout
                        .PaddingValues(bottom = 28.dp),
            ) {
                itemsIndexed(sortedQueue, key = { _, track -> track.id }) { index, track ->
                    val selected = track.id == playerState.currentTrack?.id
                    if (editMode) {
                        ReorderableItem(reorderableLazyListState, key = track.id) { isDragging ->
                            val reorderScope = this
                            Surface(
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .animateItem(),
                                shape = RoundedCornerShape(0.dp),
                                color = Color.Transparent,
                                tonalElevation = if (isDragging) 6.dp else 0.dp,
                            ) {
                                QueueTrackRow(
                                    index = index + 1,
                                    track = track,
                                    selected = selected,
                                    editMode = true,
                                    checked = track.id in selectedTrackIds,
                                    showDivider = index != sortedQueue.lastIndex,
                                    enabled = enabled,
                                    dragHandleModifier = with(reorderScope) { Modifier.draggableHandle() },
                                    onClick = { toggleTrack(track) },
                                    onLongClick = { },
                                )
                            }
                        }
                    } else {
                        QueueTrackRow(
                            index = index + 1,
                            track = track,
                            selected = selected,
                            editMode = false,
                            checked = false,
                            showDivider = index != sortedQueue.lastIndex,
                            enabled = enabled,
                            dragHandleModifier = Modifier,
                            onClick = { onQueueTrackClick(track) },
                            onLongClick = { enterEditMode(track) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun playerQueueSortLabel(sort: PlayerQueueSort): String =
    when (sort) {
        PlayerQueueSort.Custom -> stringResource(R.string.custom_order)
        PlayerQueueSort.DateAdded -> stringResource(R.string.date_added)
        PlayerQueueSort.Name -> stringResource(R.string.name)
        PlayerQueueSort.Artist -> stringResource(R.string.artist)
    }

@OptIn(ExperimentalAnimationApi::class, ExperimentalFoundationApi::class)
@Composable
private fun QueueTrackRow(
    index: Int,
    track: Track,
    selected: Boolean,
    editMode: Boolean,
    checked: Boolean,
    showDivider: Boolean,
    enabled: Boolean,
    dragHandleModifier: Modifier,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .combinedClickable(
                        enabled = enabled,
                        onClick = onClick,
                        onLongClick = onLongClick,
                    ).padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier.size(width = 34.dp, height = 48.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                AnimatedContent(
                    targetState = editMode,
                    transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(120)) },
                    label = "queue-row-selection",
                ) { editing ->
                    if (editing) {
                        Icon(
                            if (checked) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (checked) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    } else {
                        Text(
                            text = index.toString(),
                            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 16.sp,
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                        )
                    }
                }
            }
            AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 12.dp),
            ) {
                Text(
                    track.title,
                    color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontSize = 17.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                )
                Text(
                    track.artist,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontSize = 13.sp,
                )
            }
            AnimatedContent(
                targetState = editMode,
                transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(120)) },
                label = "queue-row-trailing",
            ) { editing ->
                if (editing) {
                    Box(
                        modifier =
                            dragHandleModifier
                                .padding(start = 8.dp)
                                .size(40.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Default.DragIndicator,
                            contentDescription = null,
                            modifier = Modifier.size(24.dp),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                } else {
                    Text(
                        formatDuration(track.durationMs),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 13.sp,
                        modifier = Modifier.padding(start = 8.dp),
                    )
                }
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 58.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.45f),
            )
        }
    }
}

@Composable
private fun SeekBar(
    positionMs: Long,
    bufferedPositionMs: Long,
    durationMs: Long,
    loading: Boolean,
    enabled: Boolean,
    accent: Color,
    showBufferedProgress: Boolean,
    onSeek: (Long) -> Unit,
) {
    val onSurface = MaterialTheme.colorScheme.onSurface
    val density = LocalDensity.current
    var dragging by remember { mutableStateOf(false) }
    var sliderValue by remember { mutableFloatStateOf(positionMs.coerceAtLeast(0L).toFloat()) }
    var loadingPhase by remember { mutableFloatStateOf(0f) }
    val safeDuration = durationMs.coerceAtLeast(0L)
    val displayPosition = if (dragging) sliderValue.roundToLong() else positionMs

    LaunchedEffect(positionMs, safeDuration, dragging) {
        if (!dragging) {
            sliderValue = positionMs.coerceIn(0L, safeDuration.coerceAtLeast(1L)).toFloat()
        }
    }

    LaunchedEffect(loading) {
        if (!loading) {
            loadingPhase = 0f
            return@LaunchedEffect
        }
        while (true) {
            val frameMs = withFrameNanos { it / 1_000_000L }
            loadingPhase = (frameMs % 1200L) / 1200f
        }
    }

    Column(modifier = Modifier.fillMaxWidth()) {
        Canvas(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .height(24.dp)
                    .pointerInput(enabled, safeDuration) {
                        if (!enabled || safeDuration <= 0L) return@pointerInput
                        awaitEachGesture {
                            val down = awaitFirstDown()
                            dragging = true

                            fun updateValue(x: Float) {
                                val width = size.width.toFloat().coerceAtLeast(1f)
                                sliderValue =
                                    ((x.coerceIn(0f, width) / width) * safeDuration).coerceIn(
                                        0f,
                                        safeDuration.toFloat(),
                                    )
                            }

                            updateValue(down.position.x)
                            drag(down.id) { change ->
                                updateValue(change.position.x)
                                change.consume()
                            }
                            dragging = false
                            onSeek(sliderValue.roundToLong().coerceIn(0L, safeDuration))
                        }
                    },
        )
        {
            val trackHeight = with(density) { 4.dp.toPx() }
            val thumbRadius = with(density) { 5.dp.toPx() }
            val centerY = size.height / 2f
            val progress =
                if (safeDuration > 0L) {
                    (sliderValue / safeDuration.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                }
            val bufferedProgress =
                if (safeDuration > 0L) {
                    (bufferedPositionMs.coerceAtLeast(positionMs) / safeDuration.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                }
            val thumbX = size.width * progress
            val bufferedX = size.width * bufferedProgress
            val activeColor = if (enabled && safeDuration > 0L) accent else onSurface.copy(alpha = 0.35f)
            val inactiveColor = if (enabled && safeDuration > 0L) accent.copy(alpha = 0.18f) else onSurface.copy(alpha = 0.15f)

            drawLine(
                color = onSurface.copy(alpha = 0.15f),
                start = Offset(0f, centerY),
                end = Offset(size.width, centerY),
                strokeWidth = trackHeight,
                cap = StrokeCap.Round,
            )
            if (loading && enabled) {
                val segmentWidth = size.width * 0.28f
                val startX = ((size.width + segmentWidth) * loadingPhase) - segmentWidth
                drawLine(
                    color = Color.White.copy(alpha = 0.72f),
                    start = Offset(startX.coerceIn(0f, size.width), centerY),
                    end = Offset((startX + segmentWidth).coerceIn(0f, size.width), centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            if (showBufferedProgress) {
                drawLine(
                    color = Color.White.copy(alpha = if (enabled && safeDuration > 0L) 0.62f else 0.18f),
                    start = Offset(0f, centerY),
                    end = Offset(bufferedX, centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            if (progress < 0.995f && bufferedProgress <= progress + 0.01f && enabled && safeDuration > 0L) {
                drawLine(
                    color = inactiveColor,
                    start = Offset(thumbX, centerY),
                    end = Offset((thumbX + with(density) { 18.dp.toPx() }).coerceAtMost(size.width), centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            drawLine(
                color = activeColor,
                start = Offset(0f, centerY),
                end = Offset(thumbX, centerY),
                strokeWidth = trackHeight,
                cap = StrokeCap.Round,
            )
            drawCircle(
                color = activeColor,
                radius = thumbRadius,
                center = Offset(thumbX, centerY),
            )
        }
        Row(Modifier.fillMaxWidth()) {
            Text(formatDuration(displayPosition), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.weight(1f))
            Text(formatDuration(durationMs), color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Controls(
    isPlaying: Boolean,
    isBuffering: Boolean,
    shuffle: Boolean,
    repeatMode: Int,
    hasTrack: Boolean,
    enabled: Boolean,
    accent: Color,
    onShuffle: () -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(top = 16.dp, bottom = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        AccentOptionButton(
            active = shuffle,
            enabled = enabled && hasTrack,
            accent = accent,
            onClick = onShuffle,
        ) {
            Icon(Icons.Default.Shuffle, contentDescription = "Shuffle")
        }
        IconButton(onClick = onPrevious, enabled = enabled && hasTrack) {
            Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(38.dp))
        }
        IconButton(onClick = onPlayPause, enabled = enabled && hasTrack, modifier = Modifier.size(72.dp)) {
            if (isBuffering) {
                CircularProgressIndicator(
                    modifier = Modifier.size(54.dp),
                    color = accent,
                    strokeWidth = 4.dp,
                )
            } else {
                Icon(
                    if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                    contentDescription = "Play or pause",
                    modifier = Modifier.size(54.dp),
                )
            }
        }
        IconButton(onClick = onNext, enabled = enabled && hasTrack) {
            Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(38.dp))
        }
        AccentOptionButton(
            active = repeatMode != Player.REPEAT_MODE_OFF,
            enabled = enabled && hasTrack,
            accent = accent,
            onClick = onRepeat,
        ) {
            Icon(
                if (repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                contentDescription =
                    when (repeatMode) {
                        Player.REPEAT_MODE_ONE -> "Repeat one"
                        Player.REPEAT_MODE_ALL -> "Repeat all"
                        else -> "Repeat off"
                    },
            )
        }
    }
}

@Composable
private fun AccentOptionButton(
    active: Boolean,
    enabled: Boolean,
    accent: Color,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    val contentColor =
        when {
            !enabled -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.38f)
            active -> accent
            else -> MaterialTheme.colorScheme.onSurface
        }
    IconButton(onClick = onClick, enabled = enabled) {
        androidx.compose.runtime.CompositionLocalProvider(
            androidx.compose.material3.LocalContentColor provides contentColor,
            content = content,
        )
    }
}

private fun formatDuration(valueMs: Long): String {
    val totalSeconds = (valueMs / 1000).coerceAtLeast(0)
    val minutes = totalSeconds / 60
    val seconds = totalSeconds % 60
    return "%d:%02d".format(minutes, seconds)
}

private fun AudioInfo.formatAudioInfo(): String? {
    val parts =
        listOfNotNull(
            codec,
            bitDepth?.let { "$it-bit" },
            sampleRate?.let { rate ->
                if (rate >= 1000) {
                    val khz = rate / 1000f
                    if (rate % 1000 == 0) {
                        "${rate / 1000} kHz"
                    } else {
                        "%.1f kHz".format(khz)
                    }
                } else {
                    "$rate Hz"
                }
            },
            bitrate?.let { "${it / 1000} kbps" },
            channels?.let { if (it > 2) "$it channels" else "" },
        ).filter { it.isNotBlank() }
    return parts.takeIf { it.isNotEmpty() }?.joinToString(" • ")
}

private fun Track.isVgmstreamTrack(): Boolean = BuildConfig.IS_VGM_BUILD && uri.scheme.equals("file", ignoreCase = true)

@Composable
private fun PlayerChannelOutputDialog(
    selectedValue: String,
    onDismiss: () -> Unit,
    onSelect: (String) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.channel_output)) },
        text = {
            Column {
                playerChannelOutputOptions.forEach { option ->
                    Row(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { onSelect(option.value) }
                                .padding(horizontal = 12.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val selected = option.value == selectedValue
                        Icon(
                            if (selected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(24.dp),
                        )
                        Text(
                            text = stringResource(option.labelRes),
                            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            modifier =
                                Modifier
                                    .weight(1f)
                                    .padding(start = 14.dp),
                        )
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

private val sleepTimerPresets = listOf(15, 30, 45, 60)

private fun formatSleepTimer(remainingMs: Long): String {
    val totalSeconds = (remainingMs / 1000L).coerceAtLeast(0L)
    return String.format(Locale.US, "%d:%02d", totalSeconds / 60L, totalSeconds % 60L)
}

@Composable
private fun sleepTimerMenuLabel(playerState: PlayerState): String {
    val remaining = playerState.sleepTimerRemainingMs
    return when {
        remaining > 0L -> stringResource(R.string.sleep_timer_active, formatSleepTimer(remaining))
        playerState.sleepTimerEndOfTrack -> stringResource(R.string.sleep_timer_end_of_track_active)
        else -> stringResource(R.string.sleep_timer)
    }
}

@Composable
private fun SleepTimerRow(
    label: String,
    tint: Color = MaterialTheme.colorScheme.onSurface,
    onClick: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(8.dp))
                .clickable(onClick = onClick)
                .padding(horizontal = 12.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text = label, color = tint)
    }
}

@Composable
private fun SleepTimerDialog(
    remainingMs: Long,
    endOfTrack: Boolean,
    onDismiss: () -> Unit,
    onSelectMinutes: (Int) -> Unit,
    onSelectEndOfTrack: () -> Unit,
    onCancelTimer: () -> Unit,
    onCustom: () -> Unit,
) {
    val active = remainingMs > 0L || endOfTrack
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sleep_timer)) },
        text = {
            Column {
                if (active) {
                    Text(
                        text =
                            if (endOfTrack) {
                                stringResource(R.string.sleep_timer_end_of_track_active)
                            } else {
                                stringResource(R.string.sleep_timer_active, formatSleepTimer(remainingMs))
                            },
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                }
                sleepTimerPresets.forEach { minutes ->
                    SleepTimerRow(
                        label = stringResource(R.string.sleep_timer_minutes, minutes),
                        onClick = { onSelectMinutes(minutes) },
                    )
                }
                SleepTimerRow(
                    label = stringResource(R.string.sleep_timer_custom),
                    onClick = onCustom,
                )
                SleepTimerRow(
                    label = stringResource(R.string.sleep_timer_end_of_track),
                    onClick = onSelectEndOfTrack,
                )
                if (active) {
                    SleepTimerRow(
                        label = stringResource(R.string.sleep_timer_off),
                        tint = MaterialTheme.colorScheme.error,
                        onClick = onCancelTimer,
                    )
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

@Composable
private fun SleepTimerCustomDialog(
    onDismiss: () -> Unit,
    onConfirm: (Int) -> Unit,
) {
    var text by rememberSaveable { mutableStateOf("") }
    val minutes = text.toIntOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sleep_timer_custom_title)) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { value -> text = value.filter { it.isDigit() }.take(3) },
                label = { Text(stringResource(R.string.sleep_timer_custom_hint)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            )
        },
        confirmButton = {
            TextButton(
                onClick = { minutes?.let(onConfirm) },
                enabled = minutes != null && minutes > 0,
            ) {
                Text(stringResource(R.string.ok))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

private suspend fun loadTrackSeedColor(
    context: Context,
    artwork: Uri?,
    trackUri: Uri,
): Int? {
    val cacheKey = "$artwork|$trackUri"
    if (artworkSeedColorCache.containsKey(cacheKey)) {
        return artworkSeedColorCache[cacheKey]
    }

    val seedColor =
        withContext(Dispatchers.IO) {
            artwork?.let { loadSeedColorWithCoil(context, it) }
                ?: loadSeedColorWithCoil(context, trackUri)
                ?: loadEmbeddedSeedColor(context, trackUri)
        }

    artworkSeedColorCache[cacheKey] = seedColor
    return seedColor
}

private suspend fun loadSeedColorWithCoil(
    context: Context,
    uri: Uri,
): Int? {
    return runCatching {
        val request =
            ImageRequest
                .Builder(context)
                .data(uri)
                .size(192)
                .build()
        val result = ImageLoader(context).execute(request) as? SuccessResult
        val image = result?.image ?: return@runCatching null
        val bitmap = image.toBitmap(image.width.coerceAtLeast(1), image.height.coerceAtLeast(1))
        bitmap.toPaletteSeedColor()
    }.getOrNull()
}

private fun loadEmbeddedSeedColor(
    context: Context,
    trackUri: Uri,
): Int? {
    return runCatching {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, trackUri)
            val bytes = retriever.embeddedPicture ?: return@runCatching null
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@runCatching null
            bitmap.toPaletteSeedColor()
        } finally {
            retriever.release()
        }
    }.getOrNull()
}

private fun android.graphics.Bitmap.toPaletteSeedColor(): Int? {
    val palette =
        Palette
            .from(this)
            .maximumColorCount(24)
            .generate()
    return palette.vibrantSwatch?.rgb
        ?: palette.lightVibrantSwatch?.rgb
        ?: palette.darkVibrantSwatch?.rgb
        ?: palette.mutedSwatch?.rgb
        ?: palette.dominantSwatch?.rgb
}

private fun miniPlayerAccentFromSeed(
    seedColor: Int,
    darkTheme: Boolean,
): MiniPlayerAccent {
    val palette = TonalPalette.fromInt(seedColor)
    return if (darkTheme) {
        MiniPlayerAccent(
            primary = Color(palette.tone(70)),
            container = Color(palette.tone(35)),
            onContainer = Color(palette.tone(90)),
            fullscreen = Color(palette.tone(10)),
            onFullscreen = Color(palette.tone(90)),
        )
    } else {
        MiniPlayerAccent(
            primary = Color(palette.tone(40)),
            container = Color(palette.tone(85)),
            onContainer = Color(palette.tone(10)),
            fullscreen = Color(palette.tone(96)),
            onFullscreen = Color(palette.tone(10)),
        )
    }
}
AYRA_PZAICCTMTB

mkdir -p "$(dirname app/src/main/res/values/strings.xml)"
cat > app/src/main/res/values/strings.xml <<'AYRA_IOFFUSDQDZ'
<resources>
    <string name="app_name">Ayra Music</string>
    <string name="settings">Settings</string>
    <string name="menu">Menu</string>
    <string name="back">Back</string>
    <string name="cancel">Cancel</string>
    <string name="ok">OK</string>
    <string name="update_available_title">Update available: %1$s</string>
    <string name="update_available_subtitle">Tap to review the changelog and install the latest version.</string>
    <string name="update_now">Update now</string>
    <string name="skip_version">Skip version</string>
    <string name="update_changelog_empty">No changelog provided.</string>
    <string name="youtube_music_disabled">YouTube Music Disabled</string>
    <string name="youtube_music_disabled_message">YouTube Music is not enabled. Please enable it in Settings to play online music.</string>
    <string name="youtube_favorites">YouTube Favorites</string>
    <string name="show_audio_info">Show audio info</string>
    <string name="show_audio_info_subtitle">Display codec, bit depth, sample rate, and channels in the player</string>
    <string name="custom_buttons">Custom buttons</string>
    <string name="custom_buttons_subtitle">Map physical buttons to player actions</string>
    <string name="custom_buttons_enabled">Enable custom buttons</string>
    <string name="custom_buttons_enabled_subtitle">Allow physical buttons to control the player</string>
    <string name="interface_buttons">Interface buttons</string>
    <string name="interface_buttons_subtitle">Button functions when outside fullscreen player</string>
    <string name="button_1">Button 1</string>
    <string name="button_2">Button 2</string>
    <string name="fullscreen_buttons">Fullscreen player buttons</string>
    <string name="fullscreen_buttons_subtitle">Button functions when inside fullscreen player</string>
    <string name="btn_play_pause">Play/Pause</string>
    <string name="btn_seek_back">Seek -10s</string>
    <string name="btn_seek_forward">Seek +10s</string>
    <string name="btn_next">Next</string>
    <string name="btn_previous">Previous</string>
    <string name="btn_random">Random toggle</string>
    <string name="btn_favorite">Favorite toggle</string>
    <string name="btn_loop">Loop toggle</string>
    <string name="btn_lyric">Lyric toggle</string>
    <string name="btn_add_to">Add to</string>
    <string name="btn_menu">Menu</string>
    <string name="btn_not_set">Not set</string>
    <string name="press_button">Press a button\u2026</string>
    <string name="done">Done</string>
    <string name="appearance">Appearance</string>
    <string name="music">Music</string>
    <string name="look_and_feel">Look and feel</string>
    <string name="look_and_feel_subtitle">Theme, color palette, and preview</string>
    <string name="player">Player</string>
    <string name="player_subtitle">Speed and crossfade</string>
    <string name="library">Library</string>
    <string name="library_subtitle">Scanner and cached local library</string>
    <string name="vgmstream">vgmstream</string>
    <string name="vgmstream_subtitle">Loop, fade, subsong, and channel output</string>
    <string name="about_developer">Developed by AyraHikari</string>
    <string name="telegram">Telegram</string>
    <string name="github">GitHub</string>
    <string name="preview_palette_description">Preview updates with your selected palette.</string>
    <string name="material_you">Material You</string>
    <string name="colors">Colors</string>
    <string name="style">Style</string>
    <string name="follow_system_theme">Follow system theme</string>
    <string name="follow_system_theme_subtitle">Use the Android light or dark setting</string>
    <string name="use_dark_theme">Use dark theme</string>
    <string name="use_dark_theme_subtitle">Force dark colors when system following is off</string>
    <string name="use_amoled_mode">Use AMOLED mode</string>
    <string name="use_amoled_mode_subtitle">Use black background and surfaces in dark theme</string>
    <string name="disable_album_dynamic_color">Disable album dynamic color</string>
    <string name="disable_album_dynamic_color_subtitle">Use Material You colors for mini and fullscreen player instead of artwork palette</string>
    <string name="mini_player_style">Mini Player style</string>
    <string name="mini_player_style_subtitle">Choose how the collapsed player is shaped</string>
    <string name="mini_player_style_floating">Floating rounded</string>
    <string name="mini_player_style_filled">Filled square</string>
    <string name="play_speed">Play speed</string>
    <string name="play_speed_subtitle">Playback speed for Media3 playback</string>
    <string name="crossfade_each_track">Crossfade each track</string>
    <string name="crossfade_each_track_subtitle">Saved for playback transition behavior</string>
    <string name="fancy_player">Fancy Player</string>
    <string name="fancy_player_subtitle">Use blurred cover art and a dark artwork-tinted overlay behind the fullscreen player</string>
    <string name="fancy_background">Fancy Background</string>
    <string name="fancy_background_subtitle">Use blurred current cover art behind the main music screen</string>
    <string name="stop_on_recent_close">Stop player app when app closed from recent</string>
    <string name="stop_on_recent_close_subtitle">Stop playback service when the task is removed</string>
    <string name="pause_when_volume_zero">Pause when volume is zero</string>
    <string name="pause_when_volume_zero_subtitle">Pause playback while the music stream volume is muted</string>
    <string name="disabled">Disabled</string>
    <string name="loop_mode">Loop mode</string>
    <string name="loop_mode_subtitle">Loop behavior for vgmstream formats</string>
    <string name="loop_mode_follow_app">Follow app</string>
    <string name="loop_mode_normal">Normal</string>
    <string name="loop_mode_forever">Loop forever</string>
    <string name="loop_mode_ignore">Ignore loop points</string>
    <string name="loop_count">Loop count</string>
    <string name="loop_count_subtitle">Default is 2.0, maximum is 99.0</string>
    <string name="invalid_loop_count">Enter a value from 0.0 to 99.0</string>
    <string name="fade_length">Fade length</string>
    <string name="fade_length_subtitle">Fade-out duration after loop limit</string>
    <string name="fade_delay">Fade delay</string>
    <string name="fade_delay_subtitle">Delay before fade-out starts</string>
    <string name="disable_subsongs">Disable subsongs</string>
    <string name="disable_subsongs_subtitle">Ignore detected subsong entries</string>
    <string name="downmix">Downmix</string>
    <string name="downmix_subtitle">Mix output to a fixed channel count</string>
    <string name="downmix_channel">Downmix channel</string>
    <string name="downmix_channel_subtitle">Output channel count</string>
    <string name="channel_output">Channel output</string>
    <string name="channel_output_subtitle">Select a specific source channel layout</string>
    <string name="channel_output_auto">Auto</string>
    <string name="channel_output_all">All channels</string>
    <string name="channel_output_1">Channel 1</string>
    <string name="channel_output_2">Channel 2</string>
    <string name="channel_output_3">Channel 3</string>
    <string name="channel_output_4">Channel 4</string>
    <string name="channel_output_stereo12">Stereo 1/2</string>
    <string name="channel_output_stereo34">Stereo 3/4</string>
    <string name="scanner">Scanner</string>
    <string name="scanner_subtitle">Local device audio from MediaStore and enabled file scanners</string>
    <string name="scan_now">Click to re-scan</string>
    <string name="scanning">Scanning local music</string>
    <string name="cache">Cache</string>
    <string name="cache_subtitle">Room cache with background refresh</string>
    <string name="stream_cache">Stream cache</string>
    <string name="stream_cache_subtitle">Cached online music. Auto clear after 7 days.</string>
    <string name="clear_cache">Clear cache</string>
    <string name="clear_cache_confirm">Erase cached online streams?\nPlayback will stream them again when needed.</string>
    <string name="cache_cleared">Cache cleared</string>
    <string name="hide_folder">Hide folder</string>
    <string name="hidden_count">%1$d hidden</string>
    <string name="selected_count">%1$d selected</string>
    <string name="select_folder">Select folder</string>
    <string name="enabled">Enabled</string>
    <string name="no_track_selected">No track selected</string>
    <string name="loading_lyric">Loading lyric</string>
    <string name="no_lyric_found">No lyric found</string>
    <string name="no_lyric_found_description">Try another title or artist</string>
    <string name="search_lyric">Search lyric</string>
    <string name="search_lyric_description">Find lyric from online site</string>
    <string name="delete_lyric">Delete lyric</string>
    <string name="download_lyric">Download lyric</string>
    <string name="download">Download</string>
    <string name="downloads">Downloads</string>
    <string name="downloading">Downloading</string>
    <string name="download_complete">Download complete</string>
    <string name="download_cancelled">Download cancelled</string>
    <string name="download_failed">Download failed</string>
    <string name="download_music_confirm">Download this YouTube Music track to Downloads/AyraMusic?</string>
    <string name="download_progress">Download progress</string>
    <string name="favorite">Favorite</string>
    <string name="playlist">Playlist</string>
    <string name="playlist_settings_subtitle">Import and export custom playlists</string>
    <string name="playlist_layout">Playlist layout</string>
    <string name="import_playlist">Import</string>
    <string name="import_playlist_subtitle">Import m3u, m3u8, or ams playlist files</string>
    <string name="import_success">Playlist imported successfully</string>
    <string name="import_failed">Failed to import playlist</string>
    <string name="export_playlist">Export</string>
    <string name="export_playlist_subtitle">Export custom playlists as a JSON file</string>
    <string name="track">Track</string>
    <string name="album">Album</string>
    <string name="artist">Artist</string>
    <string name="folder">Folder</string>
    <string name="search">Search</string>
    <string name="close">Close</string>
    <string name="allow_music_access">Allow music access</string>
    <string name="allow_music_access_subtitle">Music needs audio permission to load tracks from your device.</string>
    <string name="grant_permission">Grant permission</string>
    <string name="full_file_access_required">Full file access required</string>
    <string name="full_file_access_required_subtitle">This VGM build needs full file access to scan game music folders. Without it, scanning cannot find those files.</string>
    <string name="favorite_empty">Favorite tracks, artists, folders, albums, and playlists will appear here.</string>
    <string name="playlist_empty">No playlists yet</string>
    <string name="empty_state_subtitle">Create a playlist to start organizing your favorite tracks.</string>
    <string name="create_playlist">Create playlist</string>
    <string name="playlist_name">Playlist name</string>
    <string name="next">Next</string>
    <string name="no_custom_playlists_found">No custom playlists found</string>
    <string name="favorite_playlist">Favorite playlist</string>
    <string name="add_tracks">Add tracks</string>
    <string name="favorite_album">Favorite album</string>
    <string name="favorite_artist">Favorite artist</string>
    <string name="favorite_folder">Favorite folder</string>
    <string name="shuffle">Shuffle</string>
    <string name="play">Play</string>
    <string name="track_menu">Track menu</string>
    <string name="playlist_menu">Playlist menu</string>
    <string name="edit">Edit</string>
    <string name="rename">Rename</string>
    <string name="select_all">Select All</string>
    <string name="unselect_all">Unselect All</string>
    <string name="select_track">Select track</string>
    <string name="select_playlist">Select playlist</string>
    <string name="add">Add</string>
    <string name="share">Share</string>
    <string name="delete">Delete</string>
    <string name="delete_permanently">Delete permanently</string>
    <string name="delete_tracks_confirm">Delete selected tracks permanently?</string>
    <string name="drag_handle">Drag handle</string>
    <string name="add_to">Add to</string>
    <string name="create_new_playlist">Create a new playlist</string>
    <string name="current_playlist">Current Playlist</string>
    <string name="no_active_playlist">No active playlist</string>
    <string name="remove_from_favorite_tracks">Remove from favorite tracks</string>
    <string name="add_to_favorite_tracks">Add to favorite tracks</string>
    <string name="search_hint">Search tracks, artists, and albums</string>
    <string name="no_artists_found">No artists found</string>
    <string name="no_albums_found">No albums found</string>
    <string name="tracks_count">%1$d tracks</string>
    <string name="artists_count">%1$d artists</string>
    <string name="albums_count">%1$d albums</string>
    <string name="tracks_duration">%1$d tracks | %2$s</string>
    <string name="tab_count">%1$s (%2$d)</string>
    <string name="selected_count_plain">%1$d selected</string>
    <string name="custom_order">Custom order</string>
    <string name="date_added">Date added</string>
    <string name="sort_date_played">Date played</string>
    <string name="sort_release">Release</string>
    <string name="sort_favorite_date">Favorite date</string>
    <string name="folder_view_tree">Tree</string>
    <string name="name">Name</string>
    <string name="show_all">Show all</string>
    <string name="search_results">Search results</string>
    <string name="no_tracks_found">No tracks found</string>
    <string name="no_folders_found">No folders found</string>
    <string name="sleep_timer">Sleep timer</string>
    <string name="now_playing">Now playing</string>
    <string name="sleep_timer_active">Sleep timer · %1$s left</string>
    <string name="sleep_timer_minutes">%1$d minutes</string>
    <string name="sleep_timer_custom">Custom…</string>
    <string name="sleep_timer_custom_title">Custom sleep timer</string>
    <string name="sleep_timer_custom_hint">Minutes</string>
    <string name="sleep_timer_end_of_track">End of current track</string>
    <string name="sleep_timer_end_of_track_active">Stops after this track</string>
    <string name="sleep_timer_off">Turn off sleep timer</string>
</resources>
AYRA_IOFFUSDQDZ

cat > patch_widget.py <<'AYRA_PATCHER_SCRIPT'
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
if "versionCode = 8" not in gradle:
    gradle = re.sub(r"versionCode = \d+", "versionCode = 8", gradle, count=1)
    write(gradle_path, gradle)

gradle = read(gradle_path)
if 'versionName = "1.4.1-widget"' not in gradle:
    gradle = re.sub(r'versionName = "[^"]*"', 'versionName = "1.4.1-widget"', gradle, count=1)
    write(gradle_path, gradle)

gradle = read(gradle_path)
if "isShrinkResources = true" not in gradle:
    gradle = gradle.replace("isShrinkResources = false", "isShrinkResources = true")
    write(gradle_path, gradle)

print("patched:", ", ".join(sorted(set(changed))) if changed else "nothing (already applied)")
AYRA_PATCHER_SCRIPT

python3 patch_widget.py
