package me.ayra.music.util

import android.content.Context

class MusicPreferences(
    context: Context,
) {
    private val preferences = context.getSharedPreferences("music_preferences", Context.MODE_PRIVATE)

    fun loadLastTab(defaultIndex: Int): Int = preferences.getInt(KEY_LAST_TAB, defaultIndex)

    fun saveLastTab(index: Int) {
        preferences.edit().putInt(KEY_LAST_TAB, index).apply()
    }

    fun loadLastTrackId(): Long = preferences.getLong(KEY_LAST_TRACK_ID, NO_TRACK_ID)

    fun saveLastTrackId(trackId: Long) {
        preferences.edit().putLong(KEY_LAST_TRACK_ID, trackId).apply()
    }

    fun loadLastQueueIds(): List<Long> =
        preferences
            .getString(KEY_LAST_QUEUE_IDS, null)
            ?.split(',')
            ?.mapNotNull { it.toLongOrNull() }
            .orEmpty()

    fun saveLastQueueIds(trackIds: List<Long>) {
        preferences.edit().putString(KEY_LAST_QUEUE_IDS, trackIds.joinToString(",")).apply()
    }

    fun loadSort(
        key: String,
        defaultValue: String,
    ): String = preferences.getString("$KEY_SORT_PREFIX$key", defaultValue) ?: defaultValue

    fun saveSort(
        key: String,
        value: String,
    ) {
        preferences.edit().putString("$KEY_SORT_PREFIX$key", value).apply()
    }

    fun loadThemeMode(): String = preferences.getString(KEY_THEME_MODE, THEME_MODE_AUTO) ?: THEME_MODE_AUTO

    fun saveThemeMode(value: String) {
        preferences.edit().putString(KEY_THEME_MODE, value).apply()
    }

    fun loadThemeColorSeed(): String = preferences.getString(KEY_THEME_COLOR_SEED, THEME_SEED_SYSTEM) ?: THEME_SEED_SYSTEM

    fun saveThemeColorSeed(value: String) {
        preferences.edit().putString(KEY_THEME_COLOR_SEED, value).apply()
    }

    fun loadAmoledMode(): Boolean = preferences.getBoolean(KEY_AMOLED_MODE, false)

    fun saveAmoledMode(value: Boolean) {
        preferences.edit().putBoolean(KEY_AMOLED_MODE, value).apply()
    }

    fun loadDisableAlbumDynamicColor(): Boolean = preferences.getBoolean(KEY_DISABLE_ALBUM_DYNAMIC_COLOR, false)

    fun saveDisableAlbumDynamicColor(value: Boolean) {
        preferences.edit().putBoolean(KEY_DISABLE_ALBUM_DYNAMIC_COLOR, value).apply()
    }

    fun loadMiniPlayerStyle(): String =
        preferences.getString(KEY_MINI_PLAYER_STYLE, MINI_PLAYER_STYLE_FLOATING) ?: MINI_PLAYER_STYLE_FLOATING

    fun saveMiniPlayerStyle(value: String) {
        val normalized =
            when (value) {
                MINI_PLAYER_STYLE_FILLED -> MINI_PLAYER_STYLE_FILLED
                else -> MINI_PLAYER_STYLE_FLOATING
            }
        preferences.edit().putString(KEY_MINI_PLAYER_STYLE, normalized).apply()
    }

    fun loadPlaybackSpeed(): Float = preferences.getFloat(KEY_PLAYBACK_SPEED, 1f).coerceIn(0.5f, 2f)

    fun savePlaybackSpeed(value: Float) {
        preferences.edit().putFloat(KEY_PLAYBACK_SPEED, value.coerceIn(0.5f, 2f)).apply()
    }

    fun loadCrossfadeSeconds(): Int = preferences.getInt(KEY_CROSSFADE_SECONDS, 0).coerceIn(0, 5)

    fun saveCrossfadeSeconds(value: Int) {
        preferences.edit().putInt(KEY_CROSSFADE_SECONDS, value.coerceIn(0, 5)).apply()
    }

    fun loadFancyPlayerEnabled(): Boolean = preferences.getBoolean(KEY_FANCY_PLAYER_ENABLED, false)

    fun saveFancyPlayerEnabled(value: Boolean) {
        preferences.edit().putBoolean(KEY_FANCY_PLAYER_ENABLED, value).apply()
    }

    fun loadFancyBackgroundEnabled(): Boolean = preferences.getBoolean(KEY_FANCY_BACKGROUND_ENABLED, false)

    fun saveFancyBackgroundEnabled(value: Boolean) {
        preferences.edit().putBoolean(KEY_FANCY_BACKGROUND_ENABLED, value).apply()
    }

    fun loadStopOnTaskRemoved(): Boolean = preferences.getBoolean(KEY_STOP_ON_TASK_REMOVED, false)

    fun saveStopOnTaskRemoved(value: Boolean) {
        preferences.edit().putBoolean(KEY_STOP_ON_TASK_REMOVED, value).apply()
    }

    fun loadPauseWhenVolumeZero(): Boolean = preferences.getBoolean(KEY_PAUSE_WHEN_VOLUME_ZERO, false)

    fun savePauseWhenVolumeZero(value: Boolean) {
        preferences.edit().putBoolean(KEY_PAUSE_WHEN_VOLUME_ZERO, value).apply()
    }

    fun loadShowAudioInfo(): Boolean = preferences.getBoolean(KEY_SHOW_AUDIO_INFO, true)

    fun saveShowAudioInfo(value: Boolean) {
        preferences.edit().putBoolean(KEY_SHOW_AUDIO_INFO, value).apply()
    }

    fun loadCustomButtonsEnabled(): Boolean = preferences.getBoolean(KEY_CUSTOM_BUTTONS_ENABLED, false)

    fun saveCustomButtonsEnabled(value: Boolean) {
        preferences.edit().putBoolean(KEY_CUSTOM_BUTTONS_ENABLED, value).apply()
    }

    fun loadInterfaceButton1(): Int = preferences.getInt(KEY_INTERFACE_BUTTON_1, 0)

    fun saveInterfaceButton1(value: Int) {
        preferences.edit().putInt(KEY_INTERFACE_BUTTON_1, value).apply()
    }

    fun loadInterfaceButton2(): Int = preferences.getInt(KEY_INTERFACE_BUTTON_2, 0)

    fun saveInterfaceButton2(value: Int) {
        preferences.edit().putInt(KEY_INTERFACE_BUTTON_2, value).apply()
    }

    fun loadFullscreenPlayPause(): Int = preferences.getInt(KEY_FULLSCREEN_PLAY_PAUSE, android.view.KeyEvent.KEYCODE_DPAD_CENTER)

    fun saveFullscreenPlayPause(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_PLAY_PAUSE, value).apply()
    }

    fun loadFullscreenSeekBack(): Int = preferences.getInt(KEY_FULLSCREEN_SEEK_BACK, android.view.KeyEvent.KEYCODE_DPAD_LEFT)

    fun saveFullscreenSeekBack(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_SEEK_BACK, value).apply()
    }

    fun loadFullscreenSeekForward(): Int = preferences.getInt(KEY_FULLSCREEN_SEEK_FORWARD, android.view.KeyEvent.KEYCODE_DPAD_RIGHT)

    fun saveFullscreenSeekForward(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_SEEK_FORWARD, value).apply()
    }

    fun loadFullscreenNext(): Int = preferences.getInt(KEY_FULLSCREEN_NEXT, android.view.KeyEvent.KEYCODE_DPAD_DOWN)

    fun saveFullscreenNext(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_NEXT, value).apply()
    }

    fun loadFullscreenPrevious(): Int = preferences.getInt(KEY_FULLSCREEN_PREVIOUS, android.view.KeyEvent.KEYCODE_DPAD_UP)

    fun saveFullscreenPrevious(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_PREVIOUS, value).apply()
    }

    fun loadFullscreenRandom(): Int = preferences.getInt(KEY_FULLSCREEN_RANDOM, android.view.KeyEvent.KEYCODE_NUMPAD_1)

    fun saveFullscreenRandom(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_RANDOM, value).apply()
    }

    fun loadFullscreenFavorite(): Int = preferences.getInt(KEY_FULLSCREEN_FAVORITE, android.view.KeyEvent.KEYCODE_NUMPAD_2)

    fun saveFullscreenFavorite(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_FAVORITE, value).apply()
    }

    fun loadFullscreenLoop(): Int = preferences.getInt(KEY_FULLSCREEN_LOOP, android.view.KeyEvent.KEYCODE_NUMPAD_3)

    fun saveFullscreenLoop(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_LOOP, value).apply()
    }

    fun loadFullscreenLyric(): Int = preferences.getInt(KEY_FULLSCREEN_LYRIC, android.view.KeyEvent.KEYCODE_NUMPAD_4)

    fun saveFullscreenLyric(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_LYRIC, value).apply()
    }

    fun loadFullscreenAddTo(): Int = preferences.getInt(KEY_FULLSCREEN_ADD_TO, android.view.KeyEvent.KEYCODE_NUMPAD_5)

    fun saveFullscreenAddTo(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_ADD_TO, value).apply()
    }

    fun loadFullscreenMenu(): Int = preferences.getInt(KEY_FULLSCREEN_MENU, android.view.KeyEvent.KEYCODE_NUMPAD_6)

    fun saveFullscreenMenu(value: Int) {
        preferences.edit().putInt(KEY_FULLSCREEN_MENU, value).apply()
    }

    fun loadHiddenFolders(): Set<String> = preferences.getStringSet(KEY_HIDDEN_FOLDERS, emptySet()).orEmpty()

    fun saveHiddenFolders(value: Set<String>) {
        preferences.edit().putStringSet(KEY_HIDDEN_FOLDERS, value).apply()
    }

    fun loadLastFolderTreePath(): List<String> =
        preferences
            .getString(KEY_LAST_FOLDER_TREE_PATH, null)
            ?.split('/')
            ?.filter { it.isNotBlank() }
            .orEmpty()

    fun saveLastFolderTreePath(value: List<String>) {
        preferences.edit().putString(KEY_LAST_FOLDER_TREE_PATH, value.joinToString("/")).apply()
    }

    fun loadShuffleEnabled(): Boolean = preferences.getBoolean(KEY_SHUFFLE_ENABLED, false)

    fun saveShuffleEnabled(value: Boolean) {
        preferences.edit().putBoolean(KEY_SHUFFLE_ENABLED, value).apply()
    }

    fun loadRepeatMode(): Int = preferences.getInt(KEY_REPEAT_MODE, 0).coerceIn(0, 2)

    fun saveRepeatMode(value: Int) {
        preferences.edit().putInt(KEY_REPEAT_MODE, value.coerceIn(0, 2)).apply()
    }

    fun loadVgmLoopMode(): String = preferences.getString(KEY_VGM_LOOP_MODE, VGM_LOOP_FOLLOW_APP) ?: VGM_LOOP_FOLLOW_APP

    fun saveVgmLoopMode(value: String) {
        preferences.edit().putString(KEY_VGM_LOOP_MODE, value).apply()
    }

    fun loadVgmLoopCount(): Float = preferences.getFloat(KEY_VGM_LOOP_COUNT, 2f).coerceIn(0f, 99f)

    fun saveVgmLoopCount(value: Float) {
        preferences.edit().putFloat(KEY_VGM_LOOP_COUNT, value.coerceIn(0f, 99f)).apply()
    }

    fun loadVgmFadeLengthSeconds(): Int = preferences.getInt(KEY_VGM_FADE_LENGTH_SECONDS, 3).coerceIn(0, 30)

    fun saveVgmFadeLengthSeconds(value: Int) {
        preferences.edit().putInt(KEY_VGM_FADE_LENGTH_SECONDS, value.coerceIn(0, 30)).apply()
    }

    fun loadVgmFadeDelaySeconds(): Int = preferences.getInt(KEY_VGM_FADE_DELAY_SECONDS, 0).coerceIn(0, 30)

    fun saveVgmFadeDelaySeconds(value: Int) {
        preferences.edit().putInt(KEY_VGM_FADE_DELAY_SECONDS, value.coerceIn(0, 30)).apply()
    }

    fun loadVgmDisableSubsongs(): Boolean = preferences.getBoolean(KEY_VGM_DISABLE_SUBSONGS, false)

    fun saveVgmDisableSubsongs(value: Boolean) {
        preferences.edit().putBoolean(KEY_VGM_DISABLE_SUBSONGS, value).apply()
    }

    fun loadVgmDownmixEnabled(): Boolean = preferences.getBoolean(KEY_VGM_DOWNMIX_ENABLED, false)

    fun saveVgmDownmixEnabled(value: Boolean) {
        preferences.edit().putBoolean(KEY_VGM_DOWNMIX_ENABLED, value).apply()
    }

    fun loadVgmDownmixChannels(): Int = preferences.getInt(KEY_VGM_DOWNMIX_CHANNELS, 2).coerceIn(1, 6)

    fun saveVgmDownmixChannels(value: Int) {
        preferences.edit().putInt(KEY_VGM_DOWNMIX_CHANNELS, value.coerceIn(1, 6)).apply()
    }

    fun loadVgmChannelOutput(): String = preferences.getString(KEY_VGM_CHANNEL_OUTPUT, "Auto") ?: "Auto"

    fun saveVgmChannelOutput(value: String) {
        preferences.edit().putString(KEY_VGM_CHANNEL_OUTPUT, value).apply()
    }

    fun registerSettingsListener(listener: android.content.SharedPreferences.OnSharedPreferenceChangeListener) {
        preferences.registerOnSharedPreferenceChangeListener(listener)
    }

    fun unregisterSettingsListener(listener: android.content.SharedPreferences.OnSharedPreferenceChangeListener) {
        preferences.unregisterOnSharedPreferenceChangeListener(listener)
    }

    companion object {
        const val THEME_MODE_AUTO = "Auto"
        const val THEME_MODE_LIGHT = "Light"
        const val THEME_MODE_DARK = "Dark"
        const val THEME_SEED_SYSTEM = "system"
        const val THEME_SEED_NEUTRAL = "neutral"
        const val MINI_PLAYER_STYLE_FLOATING = "floating"
        const val MINI_PLAYER_STYLE_FILLED = "filled"
        const val VGM_LOOP_FOLLOW_APP = "FollowApp"
        const val KEY_PLAYBACK_SPEED = "playback_speed"
        const val KEY_PAUSE_WHEN_VOLUME_ZERO = "pause_when_volume_zero"
        const val KEY_HIDDEN_FOLDERS = "hidden_folders"

        private const val KEY_LAST_TAB = "last_tab"
        private const val KEY_LAST_TRACK_ID = "last_track_id"
        private const val KEY_LAST_QUEUE_IDS = "last_queue_ids"
        private const val KEY_SORT_PREFIX = "sort_"
        private const val NO_TRACK_ID = -1L
        private const val KEY_THEME_MODE = "theme_mode"
        private const val KEY_THEME_COLOR_SEED = "theme_color_seed"
        private const val KEY_AMOLED_MODE = "amoled_mode"
        private const val KEY_DISABLE_ALBUM_DYNAMIC_COLOR = "disable_album_dynamic_color"
        private const val KEY_MINI_PLAYER_STYLE = "mini_player_style"
        private const val KEY_CROSSFADE_SECONDS = "crossfade_seconds"
        private const val KEY_FANCY_PLAYER_ENABLED = "fancy_player_enabled"
        private const val KEY_FANCY_BACKGROUND_ENABLED = "fancy_background_enabled"
        private const val KEY_SHOW_AUDIO_INFO = "show_audio_info"
        private const val KEY_CUSTOM_BUTTONS_ENABLED = "custom_buttons_enabled"
        private const val KEY_INTERFACE_BUTTON_1 = "interface_button_1"
        private const val KEY_INTERFACE_BUTTON_2 = "interface_button_2"
        private const val KEY_FULLSCREEN_PLAY_PAUSE = "fullscreen_play_pause"
        private const val KEY_FULLSCREEN_SEEK_BACK = "fullscreen_seek_back"
        private const val KEY_FULLSCREEN_SEEK_FORWARD = "fullscreen_seek_forward"
        private const val KEY_FULLSCREEN_NEXT = "fullscreen_next"
        private const val KEY_FULLSCREEN_PREVIOUS = "fullscreen_previous"
        private const val KEY_FULLSCREEN_RANDOM = "fullscreen_random"
        private const val KEY_FULLSCREEN_FAVORITE = "fullscreen_favorite"
        private const val KEY_FULLSCREEN_LOOP = "fullscreen_loop"
        private const val KEY_FULLSCREEN_LYRIC = "fullscreen_lyric"
        private const val KEY_FULLSCREEN_ADD_TO = "fullscreen_add_to"
        private const val KEY_FULLSCREEN_MENU = "fullscreen_menu"
        private const val KEY_STOP_ON_TASK_REMOVED = "stop_on_task_removed"
        private const val KEY_LAST_FOLDER_TREE_PATH = "last_folder_tree_path"
        private const val KEY_SHUFFLE_ENABLED = "shuffle_enabled"
        private const val KEY_REPEAT_MODE = "repeat_mode"
        private const val KEY_VGM_LOOP_MODE = "vgm_loop_mode"
        private const val KEY_VGM_LOOP_COUNT = "vgm_loop_count"
        private const val KEY_VGM_FADE_LENGTH_SECONDS = "vgm_fade_length_seconds"
        private const val KEY_VGM_FADE_DELAY_SECONDS = "vgm_fade_delay_seconds"
        private const val KEY_VGM_DISABLE_SUBSONGS = "vgm_disable_subsongs"
        private const val KEY_VGM_DOWNMIX_ENABLED = "vgm_downmix_enabled"
        private const val KEY_VGM_DOWNMIX_CHANNELS = "vgm_downmix_channels"
        private const val KEY_VGM_CHANNEL_OUTPUT = "vgm_channel_output"
    }
}
