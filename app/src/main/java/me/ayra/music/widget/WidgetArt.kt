package me.ayra.music.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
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
            // Bottom-anchored only: the cover keeps its real colours above this line.
            val start = height * 0.45f
            scrimPaint.shader =
                LinearGradient(
                    0f,
                    start,
                    0f,
                    height.toFloat(),
                    intArrayOf(0x00000000, 0x55000000, 0xD9000000.toInt()),
                    floatArrayOf(0f, 0.5f, 1f),
                    Shader.TileMode.CLAMP,
                )
            canvas.drawRect(0f, start, width.toFloat(), height.toFloat(), scrimPaint)
            canvas.restore()
        }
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
