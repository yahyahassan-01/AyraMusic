package me.ayra.music.ytm

import android.content.Context
import io.ktor.client.HttpClient
import io.ktor.client.engine.android.Android
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.parameter
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

class YtmRepository(context: Context) {
    private val accountRepository = YtmAccountRepository(context)

    private val client =
        HttpClient(Android) {
            install(ContentNegotiation) {
                json(
                    Json {
                        ignoreUnknownKeys = true
                        isLenient = true
                    },
                )
            }
        }

    private val json =
        Json {
            ignoreUnknownKeys = true
            isLenient = true
        }

    suspend fun getHome(countryCode: String): Result<YtmHomeResult> =
        runCatching {
            val cookie = getActiveCookie()
            val contextHeader = buildClientContext(countryCode)
            val body = buildBrowseBody("FEwhat_to_watch", countryCode)

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(body.toString())
                }

            val text = response.bodyAsText()
            parseHomeResponse(text)
        }

    suspend fun search(
        query: String,
        countryCode: String,
    ): Result<YtmSearchResult> =
        runCatching {
            if (query.isBlank()) return@runCatching YtmSearchResult()

            val cookie = getActiveCookie()
            val body = buildSearchBody(query, countryCode)

            val response =
                client.post(SEARCH_URL) {
                    header("Cookie", cookie)
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(body.toString())
                }

            val text = response.bodyAsText()
            parseSearchResponse(text)
        }

    suspend fun getLibrary(countryCode: String): Result<YtmLibraryResult> =
        runCatching {
            val cookie = getActiveCookie()
            val body = buildBrowseBody("VLwl", countryCode)

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(body.toString())
                }

            val text = response.bodyAsText()
            parseLibraryResponse(text)
        }

    suspend fun getPlaylist(
        browseId: String,
        countryCode: String,
    ): Result<List<YtmSong>> =
        runCatching {
            val cookie = getActiveCookie()
            val body = buildBrowseBody(browseId, countryCode)

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(body.toString())
                }

            val text = response.bodyAsText()
            parsePlaylistResponse(text)
        }

    suspend fun getArtist(
        browseId: String,
        countryCode: String,
    ): Result<List<YtmShelf>> =
        runCatching {
            val cookie = getActiveCookie()
            val body = buildBrowseBody(browseId, countryCode)

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(body.toString())
                }

            val text = response.bodyAsText()
            parseArtistResponse(text)
        }

    private fun getActiveCookie(): String =
        accountRepository.getSelectedAccount()?.cookie.orEmpty()

    private fun getVisitorId(): String = ""

    private fun buildClientContext(countryCode: String): JsonObject =
        buildJsonObject {
            put("clientName", "WEB")
            put("clientVersion", CLIENT_VERSION)
            put("hl", "en")
            put("gl", countryCode)
        }

    private fun buildBrowseBody(
        browseId: String,
        countryCode: String,
    ): JsonObject =
        buildJsonObject {
            put(
                "context",
                buildJsonObject {
                    put(
                        "client",
                        buildJsonObject {
                            put("clientName", "WEB")
                            put("clientVersion", CLIENT_VERSION)
                            put("hl", "en")
                            put("gl", countryCode)
                        },
                    )
                },
            )
            put("browseId", browseId)
        }

    private fun buildSearchBody(
        query: String,
        countryCode: String,
    ): JsonObject =
        buildJsonObject {
            put(
                "context",
                buildJsonObject {
                    put(
                        "client",
                        buildJsonObject {
                            put("clientName", "WEB")
                            put("clientVersion", CLIENT_VERSION)
                            put("hl", "en")
                            put("gl", countryCode)
                        },
                    )
                },
            )
            put("query", query)
        }

    private fun parseHomeResponse(text: String): YtmHomeResult {
        val root = json.parseToJsonElement(text).jsonObject
        val contents = root["contents"]?.jsonObject?.get("twoColumnBrowseResultsRenderer")?.jsonObject?.get("tabs")?.jsonArray?.get(0)?.jsonObject?.get("tabRenderer")?.jsonObject?.get("content")?.jsonObject?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray ?: return YtmHomeResult()

        val shelves = mutableListOf<YtmShelf>()
        val quickPicks = mutableListOf<YtmSong>()

        contents.forEach { section ->
            val renderer = section.jsonObject
            val musicShelf = renderer["musicShelfRenderer"]?.jsonObject
            if (musicShelf != null) {
                val title = musicShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                val items = parseShelfItems(musicShelf)
                if (title.isNotBlank()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }
            val musicCarousel = renderer["musicCarouselShelfRenderer"]?.jsonObject
            if (musicCarousel != null) {
                val title = musicCarousel["header"]?.jsonObject?.get("musicCarouselShelfBasicHeaderRenderer")?.jsonObject?.get("title")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                val items = parseCarouselItems(musicCarousel)
                if (title.isNotBlank()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }
        }

        return YtmHomeResult(shelves = shelves, quickPicks = quickPicks)
    }

    private fun parseSearchResponse(text: String): YtmSearchResult {
        val root = json.parseToJsonElement(text).jsonObject
        val contents = root["contents"]?.jsonObject?.get("twoColumnSearchResultsRenderer")?.jsonObject?.get("primaryContents")?.jsonObject?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray ?: return YtmSearchResult()

        val songs = mutableListOf<YtmSong>()
        val albums = mutableListOf<YtmAlbum>()
        val artists = mutableListOf<YtmArtist>()
        val playlists = mutableListOf<YtmPlaylist>()

        contents.forEach { section ->
            val musicResults = section.jsonObject?.get("musicShelfRenderer")?.jsonObject
            if (musicResults != null) {
                val items = musicResults["contents"]?.jsonArray ?: return@forEach
                items.forEach { item ->
                    val musicResponsive = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject ?: return@forEach
                    val flexColumns = musicResponsive["flexColumns"]?.jsonArray ?: return@forEach
                    val title = flexColumns.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                    val subtitle = flexColumns.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
                    val thumbnail = musicResponsive["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
                    val navigationEndpoint = musicResponsive["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject
                    val videoId = navigationEndpoint?.get("videoId")?.jsonPrimitive?.content
                    val browseId = navigationEndpoint?.get("browseEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

                    if (videoId != null) {
                        songs.add(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
                    } else if (browseId?.startsWith("MPRE") == true) {
                        albums.add(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                    } else if (browseId?.startsWith("UC") == true) {
                        artists.add(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                    } else if (browseId != null) {
                        playlists.add(YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                    }
                }
            }
        }

        return YtmSearchResult(songs = songs, albums = albums, artists = artists, playlists = playlists)
    }

    private fun parseLibraryResponse(text: String): YtmLibraryResult {
        val root = json.parseToJsonElement(text).jsonObject
        val contents = root["contents"]?.jsonObject?.get("singleColumnBrowseResultsRenderer")?.jsonObject?.get("tabs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("tabRenderer")?.jsonObject?.get("content")?.jsonObject?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray ?: return YtmLibraryResult()

        val playlists = mutableListOf<YtmPlaylist>()
        var likedMusic: YtmPlaylist? = null
        val mixes = mutableListOf<YtmPlaylist>()

        contents.forEach { section ->
            val musicShelf = section.jsonObject?.get("musicShelfRenderer")?.jsonObject ?: return@forEach
            val items = musicShelf["contents"]?.jsonArray ?: return@forEach
            items.forEach { item ->
                val musicItem = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject ?: return@forEach
                val flexColumns = musicItem["flexColumns"]?.jsonArray ?: return@forEach
                val title = flexColumns.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                val subtitle = flexColumns.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
                val thumbnail = musicItem["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
                val browseId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

                if (browseId != null) {
                    val playlist = YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId)
                    if (title.equals("Liked Music", ignoreCase = true)) {
                        likedMusic = playlist
                    } else if (title.contains("Mix", ignoreCase = true)) {
                        mixes.add(playlist)
                    } else {
                        playlists.add(playlist)
                    }
                }
            }
        }

        return YtmLibraryResult(playlists = playlists, likedMusic = likedMusic, mixes = mixes)
    }

    private fun parsePlaylistResponse(text: String): List<YtmSong> {
        val root = json.parseToJsonElement(text).jsonObject
        val contents = root["contents"]?.jsonObject?.get("twoColumnBrowseResultsRenderer")?.jsonObject?.get("tabs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("tabRenderer")?.jsonObject?.get("content")?.jsonObject?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray?.getOrNull(0)?.jsonObject?.get("musicPlaylistShelfRenderer")?.jsonObject?.get("contents")?.jsonArray ?: return emptyList()

        val songs = mutableListOf<YtmSong>()
        contents.forEach { item ->
            val musicItem = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject ?: return@forEach
            val flexColumns = musicItem["flexColumns"]?.jsonArray ?: return@forEach
            val title = flexColumns.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
            val subtitle = flexColumns.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
            val thumbnail = musicItem["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
            val videoId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content

            if (videoId != null) {
                songs.add(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            }
        }
        return songs
    }

    private fun parseArtistResponse(text: String): List<YtmShelf> {
        val root = json.parseToJsonElement(text).jsonObject
        val contents = root["contents"]?.jsonObject?.get("twoColumnBrowseResultsRenderer")?.jsonObject?.get("tabs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("tabRenderer")?.jsonObject?.get("content")?.jsonObject?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray ?: return emptyList()

        val shelves = mutableListOf<YtmShelf>()
        contents.forEach { section ->
            val musicShelf = section.jsonObject?.get("musicShelfRenderer")?.jsonObject ?: return@forEach
            val title = musicShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
            val items = parseShelfItems(musicShelf)
            if (title.isNotBlank()) {
                shelves.add(YtmShelf(title = title, items = items))
            }
        }
        return shelves
    }

    private fun parseShelfItems(shelf: JsonObject): List<YtmItem> {
        val items = shelf["contents"]?.jsonArray ?: return emptyList()
        return items.mapNotNull { item ->
            val musicItem = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject ?: return@mapNotNull null
            val flexColumns = musicItem["flexColumns"]?.jsonArray ?: return@mapNotNull null
            val title = flexColumns.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
            val subtitle = flexColumns.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
            val thumbnail = musicItem["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
            val videoId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content
            val browseId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

            when {
                videoId != null -> YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
                browseId?.startsWith("MPRE") == true -> YtmItem.Album(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                browseId?.startsWith("UC") == true -> YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                browseId != null -> YtmItem.Playlist(YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                else -> null
            }
        }
    }

    private fun parseCarouselItems(carousel: JsonObject): List<YtmItem> {
        val items = carousel["contents"]?.jsonArray ?: return emptyList()
        return items.mapNotNull { item ->
            val musicItem = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject
                ?: item.jsonObject?.get("musicTwoRowItemRenderer")?.jsonObject ?: return@mapNotNull null
            val title = musicItem["flexColumns"]?.jsonArray?.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content
                ?: musicItem["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
            val subtitle = musicItem["flexColumns"]?.jsonArray?.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" }
                ?: musicItem["subtitle"]?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
            val thumbnail = musicItem["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
                ?: musicItem["thumbnailRenderer"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
            val videoId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content
                ?: musicItem["navigationEndpoint"]?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content
            val browseId = musicItem["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content
                ?: musicItem["navigationEndpoint"]?.jsonObject?.get("browseEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

            when {
                videoId != null -> YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
                browseId?.startsWith("MPRE") == true -> YtmItem.Album(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                browseId?.startsWith("UC") == true -> YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                browseId != null -> YtmItem.Playlist(YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                else -> null
            }
        }
    }

    fun close() {
        client.close()
    }

    private companion object {
        const val CLIENT_VERSION = "2.20250610.01.00"
        const val BROWSE_URL = "https://music.youtube.com/youtubei/v1/browse"
        const val SEARCH_URL = "https://music.youtube.com/youtubei/v1/search"
    }
}
