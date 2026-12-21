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
