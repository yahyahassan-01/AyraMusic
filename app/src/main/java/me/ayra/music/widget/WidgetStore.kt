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
