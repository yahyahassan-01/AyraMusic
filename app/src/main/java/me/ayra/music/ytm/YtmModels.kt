package me.ayra.music.ytm

data class YtmSong(
    val id: String,
    val title: String,
    val artist: String,
    val album: String = "",
    val durationMs: Long = 0L,
    val thumbnailUrl: String? = null,
    val videoId: String? = null,
    val browseId: String? = null,
)

data class YtmPlaybackMetadata(
    val videoId: String,
    val title: String? = null,
    val artist: String? = null,
    val durationMs: Long = 0L,
    val thumbnailUrl: String? = null,
)

data class YtmAlbum(
    val id: String,
    val title: String,
    val artist: String = "",
    val year: String = "",
    val thumbnailUrl: String? = null,
    val browseId: String? = null,
)

data class YtmArtist(
    val id: String,
    val name: String,
    val thumbnailUrl: String? = null,
    val browseId: String? = null,
)

data class YtmPlaylist(
    val id: String,
    val title: String,
    val subtitle: String = "",
    val thumbnailUrl: String? = null,
    val browseId: String? = null,
    val songCount: Int = 0,
)

data class YtmShelf(
    val title: String,
    val items: List<YtmItem> = emptyList(),
)

sealed interface YtmItem {
    val id: String
    val title: String
    val thumbnailUrl: String?

    data class Song(val song: me.ayra.music.ytm.YtmSong) : YtmItem {
        override val id: String get() = song.id
        override val title: String get() = song.title
        override val thumbnailUrl: String? get() = song.thumbnailUrl
    }

    data class Album(val album: me.ayra.music.ytm.YtmAlbum) : YtmItem {
        override val id: String get() = album.id
        override val title: String get() = album.title
        override val thumbnailUrl: String? get() = album.thumbnailUrl
    }

    data class Artist(val artist: me.ayra.music.ytm.YtmArtist) : YtmItem {
        override val id: String get() = artist.id
        override val title: String get() = artist.name
        override val thumbnailUrl: String? get() = artist.thumbnailUrl
    }

    data class Playlist(val playlist: me.ayra.music.ytm.YtmPlaylist) : YtmItem {
        override val id: String get() = playlist.id
        override val title: String get() = playlist.title
        override val thumbnailUrl: String? get() = playlist.thumbnailUrl
    }
}

data class YtmSearchResult(
    val songs: List<YtmSong> = emptyList(),
    val albums: List<YtmAlbum> = emptyList(),
    val artists: List<YtmArtist> = emptyList(),
    val playlists: List<YtmPlaylist> = emptyList(),
    val shelves: List<YtmShelf> = emptyList(),
)

data class YtmHomeResult(
    val shelves: List<YtmShelf> = emptyList(),
    val quickPicks: List<YtmSong> = emptyList(),
    val continuation: String? = null,
)

data class YtmLibraryResult(
    val playlists: List<YtmPlaylist> = emptyList(),
    val likedMusic: YtmPlaylist? = null,
    val mixes: List<YtmPlaylist> = emptyList(),
    val recentSongs: List<YtmSong> = emptyList(),
)

data class YtmPlaylistDetail(
    val title: String,
    val subtitle: String = "",
    val thumbnailUrl: String? = null,
    val songs: List<YtmSong> = emptyList(),
)

data class YtmAlbumDetail(
    val title: String,
    val artist: String = "",
    val year: String = "",
    val thumbnailUrl: String? = null,
    val songs: List<YtmSong> = emptyList(),
)

enum class YtmQuality(val label: String) {
    Auto("AUTO"),
    High("HIGH"),
    Medium("MEDIUM"),
    Low("LOW"),
}

enum class YtmVideoQuality(val label: String) {
    Auto("AUTO"),
    High1080p("1080p"),
    Medium720p("720p"),
    Low480p("480p"),
}
