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
