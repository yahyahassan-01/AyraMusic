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
