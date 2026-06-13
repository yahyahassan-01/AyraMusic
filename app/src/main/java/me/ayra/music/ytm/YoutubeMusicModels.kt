package me.ayra.music.ytm

data class YoutubeMusicAccount(
    val name: String = "",
    val email: String = "",
    val thumbnailUrl: String? = null,
    val cookie: String = "",
    val selected: Boolean = false,
)

data class YoutubeMusicItem(
    val id: String = "",
    val title: String = "",
    val subtitle: String = "",
    val thumbnailUrl: String? = null,
    val type: YoutubeMusicItemType = YoutubeMusicItemType.Song,
)

enum class YoutubeMusicItemType {
    Song,
    Video,
    Album,
    Artist,
    Playlist,
}

interface YoutubeMusicRepository {
    suspend fun account(): YoutubeMusicAccount?

    suspend fun home(countryCode: String): List<YoutubeMusicItem>

    suspend fun search(
        query: String,
        countryCode: String,
    ): List<YoutubeMusicItem>

    suspend fun library(): List<YoutubeMusicItem>
}

class GuestYoutubeMusicRepository : YoutubeMusicRepository {
    override suspend fun account(): YoutubeMusicAccount? = null

    override suspend fun home(countryCode: String): List<YoutubeMusicItem> = emptyList()

    override suspend fun search(
        query: String,
        countryCode: String,
    ): List<YoutubeMusicItem> = emptyList()

    override suspend fun library(): List<YoutubeMusicItem> = emptyList()
}
