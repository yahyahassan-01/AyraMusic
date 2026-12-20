#!/usr/bin/env bash
# Adds a Samsung Music style home screen widget to AyraMusic.
# Writes the widget sources and patches the manifest, service and Gradle files.
# Safe to re-run: every file is overwritten and the patcher is idempotent.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetStore.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetStore.kt <<'AYRA_SVWLOPZW'
package me.ayra.music.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import java.io.File

/**
 * Playback state that the home screen widget renders. The playback service keeps this in sync, so
 * the widget can still draw the last known track when the app process is restarted by the launcher.
 */
data class WidgetSnapshot(
    val hasTrack: Boolean,
    val title: String,
    val artist: String,
    val isPlaying: Boolean,
    val mediaId: String,
) {
    companion object {
        val EMPTY = WidgetSnapshot(false, "", "", false, "")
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

    fun artFile(context: Context): File = File(context.filesDir, "widget_art.png")

    fun read(context: Context): WidgetSnapshot {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return WidgetSnapshot(
            hasTrack = prefs.getBoolean(KEY_HAS_TRACK, false),
            title = prefs.getString(KEY_TITLE, "").orEmpty(),
            artist = prefs.getString(KEY_ARTIST, "").orEmpty(),
            isPlaying = prefs.getBoolean(KEY_PLAYING, false),
            mediaId = prefs.getString(KEY_MEDIA_ID, "").orEmpty(),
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
            .apply()
    }

    fun loadArt(context: Context): Bitmap? {
        val file = artFile(context)
        if (!file.exists()) return null
        return runCatching { BitmapFactory.decodeFile(file.absolutePath) }.getOrNull()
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
AYRA_SVWLOPZW

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetArt.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetArt.kt <<'AYRA_SVCQLLPX'
package me.ayra.music.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.util.Log

/** Decodes album artwork into a small rounded bitmap that fits in a widget RemoteViews payload. */
object WidgetArt {
    private const val TAG = "MusicWidget"
    private const val TARGET_PX = 176
    private const val CORNER_RATIO = 0.16f

    fun load(context: Context, artworkUri: Uri?, artworkData: ByteArray?): Bitmap? {
        val raw = decode(context, artworkUri, artworkData) ?: return null
        return runCatching { roundedSquare(raw, TARGET_PX) }
            .onFailure { error -> Log.w(TAG, "Unable to build widget artwork", error) }
            .getOrNull()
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
        while (shortest / 2 >= TARGET_PX) {
            shortest /= 2
            sample *= 2
        }
        return sample
    }

    private fun roundedSquare(source: Bitmap, size: Int): Bitmap {
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        val scale = size.toFloat() / minOf(source.width, source.height).toFloat()
        val matrix = Matrix().apply {
            postScale(scale, scale)
            postTranslate(
                (size - source.width * scale) / 2f,
                (size - source.height * scale) / 2f,
            )
        }
        paint.shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(matrix)
        }
        val radius = size * CORNER_RATIO
        canvas.drawRoundRect(RectF(0f, 0f, size.toFloat(), size.toFloat()), radius, radius, paint)
        return output
    }
}
AYRA_SVCQLLPX

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetSync.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetSync.kt <<'AYRA_UWQYATEG'
package me.ayra.music.widget

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.Player
import java.util.concurrent.Executors

/**
 * Mirrors the playback session into [WidgetStore] and refreshes the home screen widgets whenever the
 * player reports a change. Attached once to the session player in MusicPlaybackService.
 */
object WidgetSync {
    private val artworkExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "ayra-widget-art")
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
        val snapshot =
            WidgetSnapshot(
                hasTrack = mediaItem != null,
                title = metadata?.title?.toString().orEmpty(),
                artist = (metadata?.artist ?: metadata?.albumArtist)?.toString().orEmpty(),
                isPlaying = player.isPlaying,
                mediaId = mediaItem?.mediaId.orEmpty(),
            )

        val previous = WidgetStore.read(appContext)
        if (previous == snapshot) return
        WidgetStore.write(appContext, snapshot)

        val artworkChanged =
            previous.mediaId != snapshot.mediaId || !WidgetStore.artFile(appContext).exists()
        if (artworkChanged) {
            val artworkUri = metadata?.artworkUri
            val artworkData = metadata?.artworkData
            val hasTrack = snapshot.hasTrack
            artworkExecutor.execute {
                val bitmap =
                    if (hasTrack) {
                        WidgetArt.load(appContext, artworkUri, artworkData)
                    } else {
                        null
                    }
                WidgetStore.saveArt(appContext, bitmap)
                mainHandler.post { MusicWidgetProvider.refreshAll(appContext) }
            }
        }

        MusicWidgetProvider.refreshAll(appContext)
    }
}
AYRA_UWQYATEG

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/WidgetActions.kt)"
cat > app/src/main/java/me/ayra/music/widget/WidgetActions.kt <<'AYRA_LBFHKVRE'
package me.ayra.music.widget

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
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
                mainHandler.postDelayed({ MusicWidgetProvider.refreshAll(appContext) }, 500L)
            },
            ContextCompat.getMainExecutor(appContext),
        )
    }
}
AYRA_LBFHKVRE

mkdir -p "$(dirname app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt)"
cat > app/src/main/java/me/ayra/music/widget/MusicWidgetProvider.kt <<'AYRA_GIHHXXJK'
package me.ayra.music.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import me.ayra.music.R

/**
 * Samsung Music style home screen widget: artwork, title, artist and transport controls that drive
 * the real playback session.
 */
class MusicWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val views = buildViews(context)
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_TOGGLE -> WidgetActions.toggle(context)
            ACTION_NEXT -> WidgetActions.next(context)
            ACTION_PREVIOUS -> WidgetActions.previous(context)
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val ACTION_TOGGLE = "me.ayra.music.widget.action.TOGGLE"
        const val ACTION_NEXT = "me.ayra.music.widget.action.NEXT"
        const val ACTION_PREVIOUS = "me.ayra.music.widget.action.PREVIOUS"

        private const val REQUEST_TOGGLE = 100
        private const val REQUEST_NEXT = 101
        private const val REQUEST_PREVIOUS = 102
        private const val REQUEST_OPEN = 103

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MusicWidgetProvider::class.java)
            val appWidgetIds = manager.getAppWidgetIds(component)
            if (appWidgetIds.isEmpty()) return
            val views = buildViews(context)
            appWidgetIds.forEach { appWidgetId ->
                manager.updateAppWidget(appWidgetId, views)
            }
        }

        private fun buildViews(context: Context): RemoteViews {
            val snapshot = WidgetStore.read(context)
            val views = RemoteViews(context.packageName, R.layout.widget_music)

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

            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_subtitle, subtitle)
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            val artwork = if (snapshot.hasTrack) WidgetStore.loadArt(context) else null
            if (artwork != null) {
                views.setImageViewBitmap(R.id.widget_art, artwork)
            } else {
                views.setImageViewResource(R.id.widget_art, R.drawable.widget_art_placeholder)
            }

            val transportVisibility = if (snapshot.hasTrack) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.widget_previous, transportVisibility)
            views.setViewVisibility(R.id.widget_next, transportVisibility)

            views.setOnClickPendingIntent(
                R.id.widget_previous,
                actionIntent(context, ACTION_PREVIOUS, REQUEST_PREVIOUS),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                actionIntent(context, ACTION_NEXT, REQUEST_NEXT),
            )
            views.setOnClickPendingIntent(
                R.id.widget_play_pause,
                actionIntent(context, ACTION_TOGGLE, REQUEST_TOGGLE),
            )

            val openIntent = openAppPendingIntent(context)
            views.setOnClickPendingIntent(R.id.widget_root, openIntent)
            views.setOnClickPendingIntent(R.id.widget_art, openIntent)
            views.setOnClickPendingIntent(R.id.widget_text, openIntent)
            return views
        }

        private fun actionIntent(context: Context, action: String, requestCode: Int): PendingIntent {
            val intent = Intent(context, MusicWidgetProvider::class.java).setAction(action)
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun openAppPendingIntent(context: Context): PendingIntent {
            val snapshot = WidgetStore.read(context)
            val intent =
                Intent(context, me.ayra.music.MainActivity::class.java)
                    .putExtra(me.ayra.music.EXTRA_OPEN_FULLSCREEN_PLAYER, snapshot.hasTrack)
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
    }
}
AYRA_GIHHXXJK

mkdir -p "$(dirname app/src/main/res/layout/widget_music.xml)"
cat > app/src/main/res/layout/widget_music.xml <<'AYRA_VMNEEOPA'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_card_background"
    android:gravity="center_vertical"
    android:orientation="horizontal"
    android:padding="12dp">

    <ImageView
        android:id="@+id/widget_art"
        android:layout_width="68dp"
        android:layout_height="68dp"
        android:contentDescription="@string/widget_album_art"
        android:scaleType="centerCrop"
        android:src="@drawable/widget_art_placeholder" />

    <LinearLayout
        android:id="@+id/widget_text"
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_marginStart="12dp"
        android:layout_weight="1"
        android:orientation="vertical">

        <TextView
            android:id="@+id/widget_title"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="@color/widget_text_primary"
            android:textSize="15sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_subtitle"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:layout_marginTop="2dp"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="@color/widget_text_secondary"
            android:textSize="12sp" />

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginTop="6dp"
            android:gravity="center_vertical"
            android:orientation="horizontal">

            <ImageView
                android:id="@+id/widget_previous"
                android:layout_width="40dp"
                android:layout_height="40dp"
                android:background="@drawable/widget_button_background"
                android:contentDescription="@string/widget_previous"
                android:padding="8dp"
                android:src="@drawable/ic_widget_previous"
                android:tint="@color/widget_icon" />

            <ImageView
                android:id="@+id/widget_play_pause"
                android:layout_width="44dp"
                android:layout_height="44dp"
                android:layout_marginStart="4dp"
                android:background="@drawable/widget_button_background"
                android:contentDescription="@string/widget_play_pause"
                android:padding="10dp"
                android:src="@drawable/ic_widget_play"
                android:tint="@color/widget_icon" />

            <ImageView
                android:id="@+id/widget_next"
                android:layout_width="40dp"
                android:layout_height="40dp"
                android:layout_marginStart="4dp"
                android:background="@drawable/widget_button_background"
                android:contentDescription="@string/widget_next"
                android:padding="8dp"
                android:src="@drawable/ic_widget_next"
                android:tint="@color/widget_icon" />
        </LinearLayout>
    </LinearLayout>
</LinearLayout>
AYRA_VMNEEOPA

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_play.xml)"
cat > app/src/main/res/drawable/ic_widget_play.xml <<'AYRA_TKSIMAHK'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M8,5v14l11,-7z" />
</vector>
AYRA_TKSIMAHK

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_pause.xml)"
cat > app/src/main/res/drawable/ic_widget_pause.xml <<'AYRA_ERFBQFRI'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,19h4V5H6v14zM14,5v14h4V5h-4z" />
</vector>
AYRA_ERFBQFRI

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_next.xml)"
cat > app/src/main/res/drawable/ic_widget_next.xml <<'AYRA_APIMTAUS'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,18l8.5,-6L6,6v12zM16,6v12h2V6h-2z" />
</vector>
AYRA_APIMTAUS

mkdir -p "$(dirname app/src/main/res/drawable/ic_widget_previous.xml)"
cat > app/src/main/res/drawable/ic_widget_previous.xml <<'AYRA_WLQAVGAR'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,6h2v12H6zM9.5,12l8.5,6V6z" />
</vector>
AYRA_WLQAVGAR

mkdir -p "$(dirname app/src/main/res/drawable/widget_card_background.xml)"
cat > app/src/main/res/drawable/widget_card_background.xml <<'AYRA_GVLRPVCY'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/widget_card" />
    <corners android:radius="24dp" />
</shape>
AYRA_GVLRPVCY

mkdir -p "$(dirname app/src/main/res/drawable/widget_button_background.xml)"
cat > app/src/main/res/drawable/widget_button_background.xml <<'AYRA_JHBEXZKZ'
<?xml version="1.0" encoding="utf-8"?>
<ripple xmlns:android="http://schemas.android.com/apk/res/android"
    android:color="@color/widget_ripple">
    <item>
        <shape android:shape="oval">
            <solid android:color="@android:color/transparent" />
        </shape>
    </item>
</ripple>
AYRA_JHBEXZKZ

mkdir -p "$(dirname app/src/main/res/drawable/widget_art_placeholder.xml)"
cat > app/src/main/res/drawable/widget_art_placeholder.xml <<'AYRA_HGTCWZWB'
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
AYRA_HGTCWZWB

mkdir -p "$(dirname app/src/main/res/values/widget_colors.xml)"
cat > app/src/main/res/values/widget_colors.xml <<'AYRA_RZWJFOMQ'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F7FFFFFF</color>
    <color name="widget_text_primary">#FF17171B</color>
    <color name="widget_text_secondary">#FF63636B</color>
    <color name="widget_icon">#FF17171B</color>
    <color name="widget_ripple">#2417171B</color>
    <color name="widget_art_placeholder">#1F17171B</color>
</resources>
AYRA_RZWJFOMQ

mkdir -p "$(dirname app/src/main/res/values-night/widget_colors.xml)"
cat > app/src/main/res/values-night/widget_colors.xml <<'AYRA_OJSOSPSO'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="widget_card">#F21C1C1E</color>
    <color name="widget_text_primary">#FFFFFFFF</color>
    <color name="widget_text_secondary">#FFB0B0B8</color>
    <color name="widget_icon">#FFFFFFFF</color>
    <color name="widget_ripple">#33FFFFFF</color>
    <color name="widget_art_placeholder">#33FFFFFF</color>
</resources>
AYRA_OJSOSPSO

mkdir -p "$(dirname app/src/main/res/values/widget_strings.xml)"
cat > app/src/main/res/values/widget_strings.xml <<'AYRA_TYAPBAIS'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="widget_label">Ayra Music widget</string>
    <string name="widget_description">Album art, track info and playback controls for Ayra Music.</string>
    <string name="widget_idle_title">Nothing playing</string>
    <string name="widget_idle_subtitle">Tap to open Ayra Music</string>
    <string name="widget_unknown_artist">Unknown artist</string>
    <string name="widget_album_art">Album art</string>
    <string name="widget_previous">Previous track</string>
    <string name="widget_next">Next track</string>
    <string name="widget_play_pause">Play or pause</string>
</resources>
AYRA_TYAPBAIS

mkdir -p "$(dirname app/src/main/res/xml/music_widget_info.xml)"
cat > app/src/main/res/xml/music_widget_info.xml <<'AYRA_KTNQTBFS'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/widget_description"
    android:initialLayout="@layout/widget_music"
    android:minHeight="96dp"
    android:minResizeHeight="80dp"
    android:minResizeWidth="180dp"
    android:minWidth="250dp"
    android:previewLayout="@layout/widget_music"
    android:resizeMode="horizontal|vertical"
    android:targetCellHeight="2"
    android:targetCellWidth="4"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen" />
AYRA_KTNQTBFS

mkdir -p "$(dirname patch_widget.py)"
cat > patch_widget.py <<'AYRA_RBXYIGFY'
#!/usr/bin/env python3
"""Wires the AyraMusic home screen widget into the fork. Safe to run more than once."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
changed = []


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
if "MusicWidgetProvider" not in manifest:
    require(manifest, "\n    </application>", manifest_path)
    receiver = """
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
    </application>"""
    manifest = manifest.replace("\n    </application>", receiver, 1)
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
    gradle = gradle.replace("versionCode = 3", "versionCode = 4", 1)
    gradle = gradle.replace('versionName = "1.2.0"', 'versionName = "1.3.0-widget"', 1)
    write(gradle_path, gradle)

print("patched:", ", ".join(sorted(set(changed))) if changed else "nothing (already applied)")
AYRA_RBXYIGFY

python3 patch_widget.py

