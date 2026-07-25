package me.ayra.music.ytm

import android.content.Context
import android.util.Log
import io.ktor.client.HttpClient
import io.ktor.client.call.body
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
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import java.security.MessageDigest

data class AudioStream(
    val itag: Int,
    val mime: String,
    val bitrate: Int,
    val url: String,
)

class YtmRepository(
    context: Context,
) {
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
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody(HOME_BROWSE_ID, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getHome() countryCode=$countryCode")
            Log.d(TAG, "getHome() request body: $bodyStr")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "getHome() response status=$status bodyLength=${text.length}")
            Log.d(TAG, "getHome() response preview: ${text.take(500)}")

            if (status.value != 200) {
                Log.e(TAG, "getHome() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parseHomeResponse(text)
            Log.d(TAG, "getHome() parsed: ${result.shelves.size} shelves, ${result.quickPicks.size} quickPicks")
            result.shelves.forEach { shelf ->
                Log.d(TAG, "  shelf '${shelf.title}': ${shelf.items.size} items")
            }
            result
        }

    suspend fun search(
        query: String,
        countryCode: String,
    ): Result<YtmSearchResult> =
        runCatching {
            if (query.isBlank()) return@runCatching YtmSearchResult()

            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body = buildSearchBody(query, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "search() query=$query countryCode=$countryCode")

            val response =
                client.post(SEARCH_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "search() response status=$status bodyLength=${text.length}")

            if (status.value != 200) {
                Log.e(TAG, "search() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parseSearchResponse(text)
            Log.d(
                TAG,
                "search() parsed: songs=${result.songs.size} albums=${result.albums.size} artists=${result.artists.size} playlists=${result.playlists.size}",
            )
            result
        }

    suspend fun getLibrary(countryCode: String): Result<YtmLibraryResult> =
        runCatching {
            Log.d(TAG, "getLibrary() countryCode=$countryCode")
            val playlists = parseLibraryResponse(browse(FE_MUSIC_LIKED_PLAYLISTS, countryCode))
            val mixes = parseLibraryResponse(browse(FE_MUSIC_MIXED_FOR_YOU, countryCode))
            val recentSongs =
                runCatching { parseHistoryResponse(browse(FE_MUSIC_HISTORY, countryCode)) }
                    .onFailure { Log.w(TAG, "getLibrary() history unavailable", it) }
                    .getOrDefault(emptyList())
            val result =
                YtmLibraryResult(
                    playlists = playlists.playlists,
                    likedMusic = playlists.likedMusic,
                    mixes = (mixes.mixes + mixes.playlists).distinctBy { it.id },
                    recentSongs = recentSongs,
                )
            Log.d(
                TAG,
                "getLibrary() parsed: playlists=${result.playlists.size} likedMusic=${result.likedMusic != null} " +
                    "mixes=${result.mixes.size} recentSongs=${result.recentSongs.size}",
            )
            result
        }

    suspend fun getSearchSuggestions(
        input: String,
        countryCode: String,
    ): Result<List<String>> =
        runCatching {
            if (input.isBlank()) return@runCatching emptyList()
            val cookie = getActiveCookie()
            val response =
                client.post("https://music.youtube.com/youtubei/v1/music/get_search_suggestions") {
                    header("Cookie", cookie)
                    header("Authorization", getSapisidHash(cookie))
                    header("X-Origin", "https://music.youtube.com")
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    contentType(ContentType.Application.Json)
                    setBody(
                        buildJsonObject {
                            putJsonObject("context") { put("client", buildClientContext(countryCode)) }
                            put("input", input)
                        }.toString(),
                    )
                }
            parseSearchSuggestions(response.bodyAsText())
        }

    private suspend fun browse(
        browseId: String,
        countryCode: String,
    ): String {
        val cookie = getActiveCookie()
        val response =
            client.post(BROWSE_URL) {
                header("Cookie", cookie)
                header("Authorization", getSapisidHash(cookie))
                header("X-Origin", "https://music.youtube.com")
                header("X-Goog-Visitor-Id", getVisitorId())
                header("X-YouTube-Client-Name", "67")
                header("X-YouTube-Client-Version", CLIENT_VERSION)
                header("Referer", "https://music.youtube.com/")
                header("Origin", "https://music.youtube.com")
                contentType(ContentType.Application.Json)
                setBody(buildBrowseBody(browseId, countryCode).toString())
            }
        val text = response.bodyAsText()
        if (response.status.value != 200) error("Browse $browseId failed: HTTP ${response.status.value}")
        return text
    }

    suspend fun getPlaylist(
        browseId: String,
        countryCode: String,
    ): Result<YtmPlaylistDetail> =
        runCatching {
            val normalizedBrowseId = browseId.takeIf { it.startsWith("VL") } ?: "VL$browseId"
            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody(normalizedBrowseId, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getPlaylist() browseId=$normalizedBrowseId countryCode=$countryCode")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "getPlaylist() response status=$status bodyLength=${text.length}")

            if (status.value != 200) {
                Log.e(TAG, "getPlaylist() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parsePlaylistResponse(text)
            Log.d(TAG, "getPlaylist() parsed: ${result.songs.size} songs")
            result
        }

    suspend fun getArtist(
        browseId: String,
        countryCode: String,
    ): Result<List<YtmShelf>> =
        runCatching {
            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody(browseId, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getArtist() browseId=$browseId countryCode=$countryCode")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "getArtist() response status=$status bodyLength=${text.length}")

            if (status.value != 200) {
                Log.e(TAG, "getArtist() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parseArtistResponse(text)
            Log.d(TAG, "getArtist() parsed: ${result.size} shelves")
            result
        }

    suspend fun getAlbum(
        browseId: String,
        countryCode: String,
    ): Result<YtmAlbumDetail> =
        runCatching {
            val text = browse(browseId, countryCode)
            val result = parseAlbumResponse(text)
            Log.d(TAG, "getAlbum() browseId=$browseId parsed=${result.songs.size} songs")
            result
        }

    private fun getActiveCookie(): String {
        val account = accountRepository.getSelectedAccount()
        return account?.cookie.orEmpty()
    }

    private fun getSapisidHash(cookie: String): String {
        val sapisid = extractCookieValue(cookie, "SAPISID")
        if (sapisid.isBlank()) {
            Log.w(TAG, "getSapisidHash() SAPISID not found in cookie")
            return ""
        }
        val timestamp = System.currentTimeMillis() / 1000
        val input = "$timestamp $sapisid https://music.youtube.com"
        val sha1 = MessageDigest.getInstance("SHA-1").digest(input.toByteArray())
        val hash = sha1.joinToString("") { "%02x".format(it) }
        return "SAPISIDHASH ${timestamp}_$hash"
    }

    private fun extractCookieValue(
        cookieHeader: String,
        name: String,
    ): String =
        cookieHeader
            .split(";")
            .map { it.trim() }
            .firstOrNull { it.startsWith("$name=") }
            ?.substringAfter("=")
            ?: ""

    private fun getVisitorId(): String = ""

    private fun buildClientContext(countryCode: String): JsonObject =
        buildJsonObject {
            put("clientName", "WEB_REMIX")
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
                            put("clientName", "WEB_REMIX")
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
                            put("clientName", "WEB_REMIX")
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
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parseHomeResponse() JSON parse failed: ${e.message}")
                Log.d(TAG, "parseHomeResponse() raw text (first 2000): ${text.take(2000)}")
                return YtmHomeResult()
            }

        val topKeys = root.keys.joinToString()
        Log.d(TAG, "parseHomeResponse() top-level keys: $topKeys")

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            val code = error?.get("code")?.jsonPrimitive?.content
            val message = error?.get("message")?.jsonPrimitive?.content
            Log.e(TAG, "parseHomeResponse() API error: code=$code message=$message")
            return YtmHomeResult()
        }

        val contentsObj = root["contents"]?.jsonObject
        Log.d(TAG, "  contents keys: ${contentsObj?.keys?.joinToString()}")

        val singleColObj = contentsObj?.get("singleColumnBrowseResultsRenderer")?.jsonObject
        val twoColObj = contentsObj?.get("twoColumnBrowseResultsRenderer")?.jsonObject

        val tabsArr =
            singleColObj?.get("tabs")?.jsonArray
                ?: twoColObj?.get("tabs")?.jsonArray
        Log.d(TAG, "  tabs array size: ${tabsArr?.size}")
        val firstTab = tabsArr?.getOrNull(0)?.jsonObject
        Log.d(TAG, "  firstTab keys: ${firstTab?.keys?.joinToString()}")
        val tabRenderer = firstTab?.get("tabRenderer")?.jsonObject
        Log.d(TAG, "  tabRenderer keys: ${tabRenderer?.keys?.joinToString()}")
        val tabContent = tabRenderer?.get("content")?.jsonObject
        Log.d(TAG, "  tabContent keys: ${tabContent?.keys?.joinToString()}")

        val sectionContents =
            tabContent
                ?.get("richGridRenderer")
                ?.jsonObject
                ?.get("contents")
                ?.jsonArray
                ?: tabContent
                    ?.get("sectionListRenderer")
                    ?.jsonObject
                    ?.get("contents")
                    ?.jsonArray
        Log.d(TAG, "  sectionContents size: ${sectionContents?.size}")

        if (sectionContents == null) {
            Log.w(TAG, "parseHomeResponse() sectionContents is null, dumping full response (first 3000):")
            Log.w(TAG, text.take(3000))
            return YtmHomeResult()
        }

        Log.d(TAG, "parseHomeResponse() found ${sectionContents.size} sections")

        val sectionListRenderer = tabContent?.get("sectionListRenderer")?.jsonObject
        val continuation =
            sectionListRenderer
                ?.get("continuations")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("nextContinuationData")
                ?.jsonObject
                ?.get("continuation")
                ?.jsonPrimitive
                ?.content
        Log.d(TAG, "  continuation: ${continuation?.take(60)}...")

        val shelves = mutableListOf<YtmShelf>()
        val quickPicks = mutableListOf<YtmSong>()

        sectionContents.forEachIndexed { index, section ->
            val renderer = section.jsonObject
            val keys = renderer.keys.joinToString()

            val richSection = renderer["richSectionRenderer"]?.jsonObject
            if (richSection != null) {
                val content = richSection["content"]?.jsonObject
                val contentKeys = content?.keys?.joinToString() ?: ""
                Log.d(TAG, "  section[$index] richSection content: $contentKeys")

                val richShelf = content?.get("richShelfRenderer")?.jsonObject
                if (richShelf != null) {
                    val title =
                        richShelf["title"]
                            ?.jsonObject
                            ?.get(
                                "runs",
                            )?.jsonArray
                            ?.getOrNull(0)
                            ?.jsonObject
                            ?.get("text")
                            ?.jsonPrimitive
                            ?.content
                            ?: ""
                    val shelfItems = richShelf["contents"]?.jsonArray ?: emptyList()
                    val parsedItems =
                        shelfItems.mapNotNull {
                            parseRichItemContent(
                                it.jsonObject
                                    ?.get("richItemRenderer")
                                    ?.jsonObject
                                    ?.get("content")
                                    ?.jsonObject,
                            )
                        }
                    Log.d(TAG, "    richShelf '$title': ${parsedItems.size} items")
                    if (title.isNotBlank() && parsedItems.isNotEmpty()) {
                        shelves.add(YtmShelf(title = title, items = parsedItems))
                    }
                }

                val richItem = content?.get("richItemRenderer")?.jsonObject
                if (richItem != null) {
                    val item = parseRichItemContent(richItem["content"]?.jsonObject)
                    if (item != null) {
                        Log.d(TAG, "    richSection richItem: ${item.title}")
                        shelves.add(YtmShelf(title = "", items = listOf(item)))
                    }
                }
            }

            val richItemDirect = renderer["richItemRenderer"]?.jsonObject
            if (richItemDirect != null) {
                val item = parseRichItemContent(richItemDirect["content"]?.jsonObject)
                if (item != null) {
                    Log.d(TAG, "  section[$index] richItem: ${item.title}")
                    shelves.add(YtmShelf(title = "", items = listOf(item)))
                }
            }

            val musicCarousel = renderer["musicCarouselShelfRenderer"]?.jsonObject
            if (musicCarousel != null) {
                val title =
                    musicCarousel["header"]
                        ?.jsonObject
                        ?.get(
                            "musicCarouselShelfBasicHeaderRenderer",
                        )?.jsonObject
                        ?.get(
                            "title",
                        )?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.getOrNull(0)
                        ?.jsonObject
                        ?.get("text")
                        ?.jsonPrimitive
                        ?.content
                        ?: ""
                val items = parseCarouselItems(musicCarousel)
                Log.d(TAG, "  section[$index] musicCarousel '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }

            val musicShelf = renderer["musicShelfRenderer"]?.jsonObject
            if (musicShelf != null) {
                val title =
                    musicShelf["title"]
                        ?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.getOrNull(0)
                        ?.jsonObject
                        ?.get("text")
                        ?.jsonPrimitive
                        ?.content
                        ?: ""
                val items = parseShelfItems(musicShelf)
                Log.d(TAG, "  section[$index] musicShelf '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }
        }

        return YtmHomeResult(shelves = shelves, quickPicks = quickPicks, continuation = continuation)
    }

    suspend fun getHomeContinuation(
        continuationToken: String,
        countryCode: String,
    ): Result<YtmHomeResult> =
        runCatching {
            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body =
                buildJsonObject {
                    put(
                        "context",
                        buildJsonObject {
                            put(
                                "client",
                                buildJsonObject {
                                    put("clientName", "WEB_REMIX")
                                    put("clientVersion", CLIENT_VERSION)
                                    put("hl", "en")
                                    put("gl", countryCode)
                                },
                            )
                        },
                    )
                    put("continuation", continuationToken)
                }
            val bodyStr = body.toString()

            Log.d(TAG, "getHomeContinuation() countryCode=$countryCode token=${continuationToken.take(60)}...")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "getHomeContinuation() response status=$status bodyLength=${text.length}")

            if (status.value != 200) {
                Log.e(TAG, "getHomeContinuation() HTTP ${status.value}: ${text.take(1000)}")
            }

            parseContinuationResponse(text)
        }

    private fun parseContinuationResponse(text: String): YtmHomeResult {
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parseContinuationResponse() JSON parse failed: ${e.message}")
                return YtmHomeResult()
            }

        val sectionListCont = root["continuationContents"]?.jsonObject?.get("sectionListContinuation")?.jsonObject
        if (sectionListCont == null) {
            Log.w(TAG, "parseContinuationResponse() no sectionListContinuation found")
            return YtmHomeResult()
        }

        val contents = sectionListCont["contents"]?.jsonArray
        val nextContinuation =
            sectionListCont["continuations"]
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("nextContinuationData")
                ?.jsonObject
                ?.get("continuation")
                ?.jsonPrimitive
                ?.content

        Log.d(TAG, "parseContinuationResponse() sections=${contents?.size} nextCont=${nextContinuation?.take(60)}...")

        val shelves = mutableListOf<YtmShelf>()
        contents?.forEachIndexed { index, section ->
            val renderer = section.jsonObject

            val musicCarousel = renderer["musicCarouselShelfRenderer"]?.jsonObject
            if (musicCarousel != null) {
                val title =
                    musicCarousel["header"]
                        ?.jsonObject
                        ?.get(
                            "musicCarouselShelfBasicHeaderRenderer",
                        )?.jsonObject
                        ?.get(
                            "title",
                        )?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.getOrNull(0)
                        ?.jsonObject
                        ?.get("text")
                        ?.jsonPrimitive
                        ?.content
                        ?: ""
                val items = parseCarouselItems(musicCarousel)
                Log.d(TAG, "  cont section[$index] musicCarousel '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }

            val musicShelf = renderer["musicShelfRenderer"]?.jsonObject
            if (musicShelf != null) {
                val title =
                    musicShelf["title"]
                        ?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.getOrNull(0)
                        ?.jsonObject
                        ?.get("text")
                        ?.jsonPrimitive
                        ?.content
                        ?: ""
                val items = parseShelfItems(musicShelf)
                Log.d(TAG, "  cont section[$index] musicShelf '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }
        }

        return YtmHomeResult(shelves = shelves, continuation = nextContinuation)
    }

    private fun parseSearchResponse(text: String): YtmSearchResult {
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parseSearchResponse() JSON parse failed: ${e.message}")
                return YtmSearchResult()
            }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseSearchResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return YtmSearchResult()
        }

        val songs = mutableListOf<YtmSong>()
        val albums = mutableListOf<YtmAlbum>()
        val artists = mutableListOf<YtmArtist>()
        val playlists = mutableListOf<YtmPlaylist>()

        val items =
            root.findObjects("musicResponsiveListItemRenderer").mapNotNull(::parseMusicResponsiveItem) +
                root.findObjects("musicTwoRowItemRenderer").mapNotNull(::parseMusicTwoRowItem)
        Log.d(TAG, "parseSearchResponse() found ${items.size} responsive items")
        items.forEach { item ->
            when (item) {
                is YtmItem.Song -> songs += item.song
                is YtmItem.Album -> albums += item.album
                is YtmItem.Artist -> artists += item.artist
                is YtmItem.Playlist -> playlists += item.playlist
            }
        }

        return YtmSearchResult(
            songs = songs.distinctBy { it.id },
            albums = albums.distinctBy { it.id },
            artists = artists.distinctBy { it.id },
            playlists = playlists.distinctBy { it.id },
        )
    }

    private fun parseLibraryResponse(text: String): YtmLibraryResult {
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parseLibraryResponse() JSON parse failed: ${e.message}")
                return YtmLibraryResult()
            }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseLibraryResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return YtmLibraryResult()
        }

        val parsed =
            (
                root.findObjects("musicResponsiveListItemRenderer").mapNotNull(::parseMusicResponsiveItem) +
                    root.findObjects("musicTwoRowItemRenderer").mapNotNull(::parseMusicTwoRowItem)
            ).filterIsInstance<YtmItem.Playlist>()
                .map { it.playlist }
                .distinctBy { it.id }
        Log.d(TAG, "parseLibraryResponse() found ${parsed.size} playlists")
        val likedMusic = parsed.firstOrNull { it.id in setOf("VLLM", "VLSE") || it.title.equals("Liked Music", true) }
        val mixes = parsed.filter { it.title.contains("Mix", true) }
        val playlists = parsed.filterNot { it == likedMusic || it in mixes }

        return YtmLibraryResult(playlists = playlists, likedMusic = likedMusic, mixes = mixes)
    }

    private fun parsePlaylistResponse(text: String): YtmPlaylistDetail {
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parsePlaylistResponse() JSON parse failed: ${e.message}")
                return YtmPlaylistDetail(title = "Playlist")
            }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parsePlaylistResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return YtmPlaylistDetail(title = "Playlist")
        }

        val songs =
            root
                .findObjects("musicResponsiveListItemRenderer")
                .mapNotNull(::parseMusicResponsiveItem)
                .filterIsInstance<YtmItem.Song>()
                .map { it.song }
        Log.d(TAG, "parsePlaylistResponse() found ${songs.size} songs")
        val header =
            root.findObjects("musicDetailHeaderRenderer").firstOrNull()
                ?: root.findObjects("musicResponsiveHeaderRenderer").firstOrNull()
        val title = header?.extractText("title").orEmpty().ifBlank { "Playlist" }
        val subtitle = header?.extractText("subtitle").orEmpty()
        val thumbnail = header?.findFirstThumbnail()
        return YtmPlaylistDetail(title, subtitle, thumbnail, songs.distinctBy { it.id })
    }

    private fun parseHistoryResponse(text: String): List<YtmSong> =
        runCatching {
            val root = json.parseToJsonElement(text)
            root
                .findObjects("musicResponsiveListItemRenderer")
                .mapNotNull(::parseMusicResponsiveItem)
                .filterIsInstance<YtmItem.Song>()
                .map { it.song }
                .distinctBy { it.id }
                .take(50)
        }.getOrElse { error ->
            Log.e(TAG, "parseHistoryResponse() failed", error)
            emptyList()
        }

    private fun parseAlbumResponse(text: String): YtmAlbumDetail {
        val root =
            runCatching { json.parseToJsonElement(text) }.getOrElse { error ->
                Log.e(TAG, "parseAlbumResponse() failed", error)
                return YtmAlbumDetail(title = "Album")
            }
        val header =
            root.findObjects("musicDetailHeaderRenderer").firstOrNull()
                ?: root.findObjects("musicResponsiveHeaderRenderer").firstOrNull()
        val title = header?.extractText("title").orEmpty().ifBlank { "Album" }
        val subtitleRuns = header?.get("subtitle")?.findTextRuns().orEmpty()
        val artist = subtitleRuns.firstOrNull { it.isNotBlank() && !YEAR_REGEX.containsMatchIn(it) }.orEmpty()
        val year = subtitleRuns.firstOrNull { YEAR_REGEX.containsMatchIn(it) }.orEmpty()
        val thumbnail = header?.findFirstThumbnail()
        val songs =
            root
                .findObjects("musicResponsiveListItemRenderer")
                .mapNotNull { renderer -> parseAlbumSong(renderer, title, artist, thumbnail) }
                .distinctBy { it.id }
        return YtmAlbumDetail(title, artist, year, thumbnail, songs)
    }

    private fun parseAlbumSong(
        renderer: JsonObject,
        album: String,
        albumArtist: String,
        albumThumbnail: String?,
    ): YtmSong? {
        val item = parseMusicResponsiveItem(renderer) as? YtmItem.Song ?: return null
        val durationText =
            renderer["fixedColumns"]
                ?.findObjects("musicResponsiveListItemFixedColumnRenderer")
                ?.firstNotNullOfOrNull { it.extractText("text") }
                .orEmpty()
        return item.song.copy(
            artist = item.song.artist.ifBlank { albumArtist },
            album = album,
            durationMs = durationText.parseDurationMs(),
            thumbnailUrl = item.song.thumbnailUrl ?: albumThumbnail,
        )
    }

    private fun parseArtistResponse(text: String): List<YtmShelf> {
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parseArtistResponse() JSON parse failed: ${e.message}")
                return emptyList()
            }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseArtistResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return emptyList()
        }

        val contents =
            root["contents"]
                ?.jsonObject
                ?.get("twoColumnBrowseResultsRenderer")
                ?.jsonObject
                ?.get("tabs")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("tabRenderer")
                ?.jsonObject
                ?.get("content")
                ?.jsonObject
                ?.get("sectionListRenderer")
                ?.jsonObject
                ?.get("contents")
                ?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parseArtistResponse() could not navigate to artist contents")
            return emptyList()
        }

        Log.d(TAG, "parseArtistResponse() found ${contents.size} sections")

        val shelves = mutableListOf<YtmShelf>()
        contents.forEach { section ->
            val musicShelf = section.jsonObject?.get("musicShelfRenderer")?.jsonObject ?: return@forEach
            val title =
                musicShelf["title"]
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.getOrNull(0)
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content ?: ""
            val items = parseShelfItems(musicShelf)
            if (title.isNotBlank()) {
                Log.d(TAG, "  artist shelf '$title': ${items.size} items")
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
            val title =
                flexColumns
                    .getOrNull(
                        0,
                    )?.jsonObject
                    ?.get(
                        "musicResponsiveListItemFlexColumnRenderer",
                    )?.jsonObject
                    ?.get(
                        "text",
                    )?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.getOrNull(0)
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content
                    ?: ""
            val subtitle =
                flexColumns
                    .getOrNull(
                        1,
                    )?.jsonObject
                    ?.get(
                        "musicResponsiveListItemFlexColumnRenderer",
                    )?.jsonObject
                    ?.get("text")
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.joinToString("") {
                        it.jsonObject["text"]?.jsonPrimitive?.content
                            ?: ""
                    }
                    ?: ""
            val thumbnail =
                musicItem["thumbnail"]
                    ?.jsonObject
                    ?.get(
                        "musicThumbnailRenderer",
                    )?.jsonObject
                    ?.get(
                        "thumbnail",
                    )?.jsonObject
                    ?.get("thumbnails")
                    ?.jsonArray
                    ?.lastOrNull()
                    ?.jsonObject
                    ?.get("url")
                    ?.jsonPrimitive
                    ?.content
            val videoId =
                musicItem["overlay"]
                    ?.jsonObject
                    ?.get(
                        "musicItemThumbnailOverlayRenderer",
                    )?.jsonObject
                    ?.get(
                        "content",
                    )?.jsonObject
                    ?.get(
                        "musicPlayButtonRenderer",
                    )?.jsonObject
                    ?.get(
                        "playNavigationEndpoint",
                    )?.jsonObject
                    ?.get("watchEndpoint")
                    ?.jsonObject
                    ?.get("videoId")
                    ?.jsonPrimitive
                    ?.content
            val browseId =
                musicItem["overlay"]
                    ?.jsonObject
                    ?.get(
                        "musicItemThumbnailOverlayRenderer",
                    )?.jsonObject
                    ?.get(
                        "content",
                    )?.jsonObject
                    ?.get(
                        "musicPlayButtonRenderer",
                    )?.jsonObject
                    ?.get(
                        "playNavigationEndpoint",
                    )?.jsonObject
                    ?.get("watchEndpoint")
                    ?.jsonObject
                    ?.get("browseId")
                    ?.jsonPrimitive
                    ?.content

            when {
                videoId != null -> {
                    YtmItem.Song(
                        YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId),
                    )
                }

                browseId?.startsWith(
                    "MPRE",
                ) == true -> {
                    YtmItem.Album(
                        YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                    )
                }

                browseId?.startsWith(
                    "UC",
                ) == true -> {
                    YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                }

                browseId != null -> {
                    YtmItem.Playlist(
                        YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                    )
                }

                else -> {
                    null
                }
            }
        }
    }

    private fun parseCarouselItems(carousel: JsonObject): List<YtmItem> {
        val items = carousel["contents"]?.jsonArray ?: return emptyList()
        return items.mapNotNull { item ->
            val musicItem =
                item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject
                    ?: item.jsonObject?.get("musicTwoRowItemRenderer")?.jsonObject ?: return@mapNotNull null
            val title =
                musicItem["flexColumns"]
                    ?.jsonArray
                    ?.getOrNull(
                        0,
                    )?.jsonObject
                    ?.get(
                        "musicResponsiveListItemFlexColumnRenderer",
                    )?.jsonObject
                    ?.get(
                        "text",
                    )?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.getOrNull(0)
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content
                    ?: musicItem["title"]
                        ?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.getOrNull(0)
                        ?.jsonObject
                        ?.get("text")
                        ?.jsonPrimitive
                        ?.content
                    ?: ""
            val subtitle =
                musicItem["flexColumns"]
                    ?.jsonArray
                    ?.getOrNull(
                        1,
                    )?.jsonObject
                    ?.get(
                        "musicResponsiveListItemFlexColumnRenderer",
                    )?.jsonObject
                    ?.get("text")
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.joinToString("") {
                        it.jsonObject["text"]?.jsonPrimitive?.content
                            ?: ""
                    }
                    ?: musicItem["subtitle"]?.jsonObject?.get("runs")?.jsonArray?.joinToString("") {
                        it.jsonObject["text"]?.jsonPrimitive?.content
                            ?: ""
                    }
                    ?: ""
            val thumbnail =
                musicItem["thumbnail"]
                    ?.jsonObject
                    ?.get(
                        "musicThumbnailRenderer",
                    )?.jsonObject
                    ?.get(
                        "thumbnail",
                    )?.jsonObject
                    ?.get("thumbnails")
                    ?.jsonArray
                    ?.lastOrNull()
                    ?.jsonObject
                    ?.get("url")
                    ?.jsonPrimitive
                    ?.content
                    ?: musicItem["thumbnailRenderer"]
                        ?.jsonObject
                        ?.get(
                            "musicThumbnailRenderer",
                        )?.jsonObject
                        ?.get(
                            "thumbnail",
                        )?.jsonObject
                        ?.get("thumbnails")
                        ?.jsonArray
                        ?.lastOrNull()
                        ?.jsonObject
                        ?.get("url")
                        ?.jsonPrimitive
                        ?.content
            val videoId =
                musicItem["overlay"]
                    ?.jsonObject
                    ?.get(
                        "musicItemThumbnailOverlayRenderer",
                    )?.jsonObject
                    ?.get(
                        "content",
                    )?.jsonObject
                    ?.get(
                        "musicPlayButtonRenderer",
                    )?.jsonObject
                    ?.get(
                        "playNavigationEndpoint",
                    )?.jsonObject
                    ?.get("watchEndpoint")
                    ?.jsonObject
                    ?.get("videoId")
                    ?.jsonPrimitive
                    ?.content
                    ?: musicItem["navigationEndpoint"]
                        ?.jsonObject
                        ?.get("watchEndpoint")
                        ?.jsonObject
                        ?.get("videoId")
                        ?.jsonPrimitive
                        ?.content
            val browseId =
                musicItem["overlay"]
                    ?.jsonObject
                    ?.get(
                        "musicItemThumbnailOverlayRenderer",
                    )?.jsonObject
                    ?.get(
                        "content",
                    )?.jsonObject
                    ?.get(
                        "musicPlayButtonRenderer",
                    )?.jsonObject
                    ?.get(
                        "playNavigationEndpoint",
                    )?.jsonObject
                    ?.get("watchEndpoint")
                    ?.jsonObject
                    ?.get("browseId")
                    ?.jsonPrimitive
                    ?.content
                    ?: musicItem["navigationEndpoint"]
                        ?.jsonObject
                        ?.get("browseEndpoint")
                        ?.jsonObject
                        ?.get("browseId")
                        ?.jsonPrimitive
                        ?.content

            when {
                videoId != null -> {
                    YtmItem.Song(
                        YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId),
                    )
                }

                browseId?.startsWith(
                    "MPRE",
                ) == true -> {
                    YtmItem.Album(
                        YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                    )
                }

                browseId?.startsWith(
                    "UC",
                ) == true -> {
                    YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                }

                browseId != null -> {
                    YtmItem.Playlist(
                        YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                    )
                }

                else -> {
                    null
                }
            }
        }
    }

    private fun parseRichItemContent(content: JsonObject?): YtmItem? {
        if (content == null) return null

        val lockup = content["lockupViewModel"]?.jsonObject
        if (lockup != null) {
            return parseLockupViewModel(lockup)
        }

        val musicResponsive = content["musicResponsiveListItemRenderer"]?.jsonObject
        if (musicResponsive != null) {
            return parseMusicResponsiveItem(musicResponsive)
        }

        val musicTwoRow = content["musicTwoRowItemRenderer"]?.jsonObject
        if (musicTwoRow != null) {
            return parseMusicTwoRowItem(musicTwoRow)
        }

        return null
    }

    private fun parseLockupViewModel(lockup: JsonObject): YtmItem? {
        val contentId = lockup["contentId"]?.jsonPrimitive?.content
        val contentType = lockup["contentType"]?.jsonPrimitive?.content

        val title =
            lockup["metadata"]
                ?.jsonObject
                ?.get("lockupMetadataViewModel")
                ?.jsonObject
                ?.get("title")
                ?.jsonObject
                ?.get("content")
                ?.jsonPrimitive
                ?.content ?: ""

        val subtitle =
            lockup["metadata"]
                ?.jsonObject
                ?.get("lockupMetadataViewModel")
                ?.jsonObject
                ?.get("metadata")
                ?.jsonObject
                ?.get("contentMetadataViewModel")
                ?.jsonObject
                ?.get("metadataRows")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("metadataParts")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("text")
                ?.jsonObject
                ?.get("content")
                ?.jsonPrimitive
                ?.content ?: ""

        val thumbnail =
            lockup["contentImage"]
                ?.jsonObject
                ?.get("collectionThumbnailViewModel")
                ?.jsonObject
                ?.get("primaryThumbnail")
                ?.jsonObject
                ?.get("thumbnailViewModel")
                ?.jsonObject
                ?.get("image")
                ?.jsonObject
                ?.get("sources")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("url")
                ?.jsonPrimitive
                ?.content

        val videoId =
            lockup["itemPlayback"]
                ?.jsonObject
                ?.get("inlinePlayerData")
                ?.jsonObject
                ?.get("onSelect")
                ?.jsonObject
                ?.get("innertubeCommand")
                ?.jsonObject
                ?.get("watchEndpoint")
                ?.jsonObject
                ?.get("videoId")
                ?.jsonPrimitive
                ?.content

        val playlistId =
            lockup["itemPlayback"]
                ?.jsonObject
                ?.get("inlinePlayerData")
                ?.jsonObject
                ?.get("onSelect")
                ?.jsonObject
                ?.get("innertubeCommand")
                ?.jsonObject
                ?.get("watchEndpoint")
                ?.jsonObject
                ?.get("playlistId")
                ?.jsonPrimitive
                ?.content

        return when {
            contentType?.contains("PLAYLIST") == true && !playlistId.isNullOrBlank() -> {
                YtmItem.Playlist(
                    YtmPlaylist(id = playlistId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = playlistId),
                )
            }

            !videoId.isNullOrBlank() -> {
                YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            }

            !contentId.isNullOrBlank() && contentType?.contains("ALBUM") == true -> {
                YtmItem.Album(YtmAlbum(id = contentId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = contentId))
            }

            !contentId.isNullOrBlank() && contentType?.contains("ARTIST") == true -> {
                YtmItem.Artist(YtmArtist(id = contentId, name = title, thumbnailUrl = thumbnail, browseId = contentId))
            }

            !contentId.isNullOrBlank() -> {
                YtmItem.Playlist(
                    YtmPlaylist(id = contentId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = contentId),
                )
            }

            else -> {
                null
            }
        }
    }

    private fun parseMusicResponsiveItem(renderer: JsonObject): YtmItem? {
        val flexColumns = renderer["flexColumns"]?.jsonArray ?: return null
        val titleRun =
            flexColumns
                .getOrNull(0)
                ?.jsonObject
                ?.get("musicResponsiveListItemFlexColumnRenderer")
                ?.jsonObject
                ?.get("text")
                ?.jsonObject
                ?.get("runs")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
        val title =
            titleRun?.get("text")?.jsonPrimitive?.content
                ?: ""
        val subtitle =
            flexColumns
                .getOrNull(
                    1,
                )?.jsonObject
                ?.get(
                    "musicResponsiveListItemFlexColumnRenderer",
                )?.jsonObject
                ?.get("text")
                ?.jsonObject
                ?.get("runs")
                ?.jsonArray
                ?.joinToString("") {
                    it.jsonObject["text"]?.jsonPrimitive?.content
                        ?: ""
                }
                ?: ""
        val thumbnail =
            renderer["thumbnail"]
                ?.jsonObject
                ?.get(
                    "musicThumbnailRenderer",
                )?.jsonObject
                ?.get(
                    "thumbnail",
                )?.jsonObject
                ?.get("thumbnails")
                ?.jsonArray
                ?.lastOrNull()
                ?.jsonObject
                ?.get("url")
                ?.jsonPrimitive
                ?.content
        val videoId =
            titleRun?.get("navigationEndpoint")?.findFirstString("videoId")
                ?: renderer["overlay"]?.findFirstString("videoId")
        val browseId =
            titleRun?.get("navigationEndpoint")?.findFirstString("browseId")
        val playlistId =
            titleRun?.get("navigationEndpoint")?.findFirstString("playlistId")
                ?: renderer["overlay"]?.findFirstString("playlistId")

        return when {
            browseId?.startsWith(
                "MPRE",
            ) == true -> {
                YtmItem.Album(
                    YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                )
            }

            browseId?.startsWith(
                "UC",
            ) == true -> {
                YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
            }

            browseId != null -> {
                YtmItem.Playlist(
                    YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                )
            }

            videoId != null -> {
                YtmItem.Song(
                    YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId),
                )
            }

            playlistId != null -> {
                YtmItem.Playlist(
                    YtmPlaylist(id = playlistId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = playlistId),
                )
            }

            else -> {
                null
            }
        }
    }

    private fun parseMusicTwoRowItem(renderer: JsonObject): YtmItem? {
        val title =
            renderer["title"]
                ?.jsonObject
                ?.get("runs")
                ?.jsonArray
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("text")
                ?.jsonPrimitive
                ?.content ?: ""
        val subtitle =
            renderer["subtitle"]
                ?.jsonObject
                ?.get(
                    "runs",
                )?.jsonArray
                ?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" }
                ?: ""
        val thumbnail =
            renderer["thumbnailRenderer"]
                ?.jsonObject
                ?.get(
                    "musicThumbnailRenderer",
                )?.jsonObject
                ?.get(
                    "thumbnail",
                )?.jsonObject
                ?.get("thumbnails")
                ?.jsonArray
                ?.lastOrNull()
                ?.jsonObject
                ?.get("url")
                ?.jsonPrimitive
                ?.content
        val videoId =
            renderer["navigationEndpoint"]
                ?.jsonObject
                ?.get("watchEndpoint")
                ?.jsonObject
                ?.get("videoId")
                ?.jsonPrimitive
                ?.content
        val browseId =
            renderer["navigationEndpoint"]
                ?.jsonObject
                ?.get(
                    "browseEndpoint",
                )?.jsonObject
                ?.get("browseId")
                ?.jsonPrimitive
                ?.content

        return when {
            videoId != null -> {
                YtmItem.Song(
                    YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId),
                )
            }

            browseId?.startsWith(
                "MPRE",
            ) == true -> {
                YtmItem.Album(
                    YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                )
            }

            browseId?.startsWith(
                "UC",
            ) == true -> {
                YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
            }

            browseId != null -> {
                YtmItem.Playlist(
                    YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                )
            }

            else -> {
                null
            }
        }
    }

    fun close() {
        client.close()
    }

    private fun getSignatureTimestamp(): Int = (System.currentTimeMillis() / 86_400_000L).toInt()

    @kotlinx.serialization.Serializable
    data class AccountInfo(
        val name: String,
        val email: String,
        val thumbnailUrl: String?,
    )

    suspend fun player(
        videoId: String,
        cookie: String,
    ): Result<PlayerResponse> =
        runCatching {
            val sapisidHash = getSapisidHash(cookie)
            val signatureTimestamp = getSignatureTimestamp()
            Log.d(TAG, "player() videoId=$videoId signatureTimestamp=$signatureTimestamp")
            playerWebRemix(videoId, cookie, sapisidHash, signatureTimestamp)
        }

    private suspend fun playerWebRemix(
        videoId: String,
        cookie: String,
        sapisidHash: String,
        signatureTimestamp: Int,
    ): PlayerResponse {
        val body =
            buildJsonObject {
                putJsonObject("context") {
                    putJsonObject("client") {
                        put("clientName", CLIENT_NAME)
                        put("clientVersion", CLIENT_VERSION)
                        put("hl", "en")
                    }
                }
                put("videoId", videoId)
                put("contentCheckOk", true)
                put("racyCheckOk", true)
                putJsonObject("playbackContext") {
                    putJsonObject("contentPlaybackContext") {
                        put("html5Preference", "HTML5_PREF_WANTS")
                        put("signatureTimestamp", signatureTimestamp)
                    }
                }
            }.toString()

        val response =
            client.post("https://music.youtube.com/youtubei/v1/player?prettyPrint=false") {
                header("Cookie", cookie)
                if (sapisidHash.isNotBlank()) {
                    header("Authorization", sapisidHash)
                }
                header("X-Origin", "https://music.youtube.com")
                header("X-Goog-AuthUser", "0")
                header("X-YouTube-Client-Name", "67")
                header("X-YouTube-Client-Version", CLIENT_VERSION)
                header("User-Agent", USER_AGENT)
                header("Referer", "https://music.youtube.com/")
                header("Origin", "https://music.youtube.com")
                contentType(ContentType.Application.Json)
                setBody(body)
            }

        return parsePlayerResponse(response.bodyAsText(), videoId)
    }

    private fun parsePlayerResponse(
        body: String,
        videoId: String,
    ): PlayerResponse {
        Log.d(TAG, "player() videoId=$videoId bodyLength=${body.length}")

        val root = json.parseToJsonElement(body).jsonObject
        val playabilityStatus =
            root["playabilityStatus"]?.jsonObject?.let {
                PlayerResponse.PlayabilityStatus(
                    status = it["status"]?.jsonPrimitive?.content,
                    reason = it["reason"]?.jsonPrimitive?.content,
                )
            }
        val streamingData =
            root["streamingData"]?.jsonObject?.let { sd ->
                val formats =
                    sd["adaptiveFormats"]
                        ?.jsonArray
                        ?.mapNotNull { f ->
                            val obj = f.jsonObject
                            PlayerResponse.StreamingData.Format(
                                itag = obj["itag"]?.jsonPrimitive?.content?.toIntOrNull() ?: return@mapNotNull null,
                                url = obj["url"]?.jsonPrimitive?.content,
                                mimeType = obj["mimeType"]?.jsonPrimitive?.content.orEmpty(),
                                bitrate = obj["bitrate"]?.jsonPrimitive?.content?.toIntOrNull() ?: 0,
                                width = obj["width"]?.jsonPrimitive?.content?.toIntOrNull(),
                                height = obj["height"]?.jsonPrimitive?.content?.toIntOrNull(),
                                contentLength = obj["contentLength"]?.jsonPrimitive?.content?.toLongOrNull(),
                                quality = obj["quality"]?.jsonPrimitive?.content,
                                fps = obj["fps"]?.jsonPrimitive?.content?.toIntOrNull(),
                                qualityLabel = obj["qualityLabel"]?.jsonPrimitive?.content,
                                averageBitrate = obj["averageBitrate"]?.jsonPrimitive?.content?.toIntOrNull(),
                                audioQuality = obj["audioQuality"]?.jsonPrimitive?.content,
                                approxDurationMs = obj["approxDurationMs"]?.jsonPrimitive?.content,
                                audioSampleRate = obj["audioSampleRate"]?.jsonPrimitive?.content,
                                audioChannels = obj["audioChannels"]?.jsonPrimitive?.content?.toIntOrNull(),
                            )
                        }.orEmpty()
                PlayerResponse.StreamingData(
                    adaptiveFormats = formats,
                    expiresInSeconds = sd["expiresInSeconds"]?.jsonPrimitive?.content,
                )
            }
        val videoDetails =
            root["videoDetails"]?.jsonObject?.let {
                PlayerResponse.VideoDetails(
                    videoId = it["videoId"]?.jsonPrimitive?.content.orEmpty(),
                    title = it["title"]?.jsonPrimitive?.content,
                    author = it["author"]?.jsonPrimitive?.content,
                    lengthSeconds = it["lengthSeconds"]?.jsonPrimitive?.content,
                    thumbnailUrl = it.findFirstThumbnail(),
                )
            }
        val playbackTracking =
            root["playbackTracking"]?.jsonObject?.let { pt ->
                PlayerResponse.PlaybackTracking(
                    videostatsPlaybackUrl =
                        pt["videostatsPlaybackUrl"]?.jsonObject?.let { url ->
                            PlayerResponse.PlaybackTracking.UrlHolder(
                                baseUrl = url["baseUrl"]?.jsonPrimitive?.content,
                            )
                        },
                    videostatsWatchtimeUrl =
                        pt["videostatsWatchtimeUrl"]?.jsonObject?.let { url ->
                            PlayerResponse.PlaybackTracking.UrlHolder(
                                baseUrl = url["baseUrl"]?.jsonPrimitive?.content,
                            )
                        },
                    atrUrl =
                        pt["atrUrl"]?.jsonObject?.let { url ->
                            PlayerResponse.PlaybackTracking.UrlHolder(
                                baseUrl = url["baseUrl"]?.jsonPrimitive?.content,
                            )
                        },
                )
            }

        val result =
            PlayerResponse(
                playabilityStatus = playabilityStatus,
                streamingData = streamingData,
                videoDetails = videoDetails,
                playbackTracking = playbackTracking,
            )

        if (result.playabilityStatus?.status == "OK") {
            Log.d(TAG, "player() OK formats=${result.streamingData?.adaptiveFormats?.size}")
        } else {
            Log.w(TAG, "player() status=${result.playabilityStatus?.status} reason=${result.playabilityStatus?.reason}")
        }
        return result
    }

    suspend fun resolveAudioUrlsForVideo(
        playerResponse: PlayerResponse,
        videoId: String,
    ): List<AudioStream> {
        val formats = playerResponse.streamingData?.adaptiveFormats ?: return emptyList()
        // TODO
        val extractedUrls =
            withContext(Dispatchers.IO) {
                PipePipeStreamResolver.resolve(videoId)
            }
        val resolvedByItag =
            formats
                .filter(PlayerResponse.StreamingData.Format::isAudio)
                .sortedByDescending { it.bitrate }
                .map {
                    extractedUrls[it.itag]?.let { url ->
                        AudioStream(
                            itag = it.itag,
                            mime = it.mimeType,
                            bitrate = it.bitrate,
                            url = url,
                        )
                    }
                }.mapNotNull { it }
        Log.d(TAG, "resolveAudioUrlsForVideo() merged ${resolvedByItag.size} PipePipe URLs by itag")
        return resolvedByItag
    }

    suspend fun refreshAccount(cookie: String): AccountInfo? =
        runCatching {
            val sapisidHash = getSapisidHash(cookie)
            val response =
                client.post("https://music.youtube.com/youtubei/v1/account/account_menu") {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-AuthUser", "0")
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(
                        buildJsonObject {
                            putJsonObject("context") {
                                putJsonObject("client") {
                                    put("clientName", "WEB_REMIX")
                                    put("clientVersion", CLIENT_VERSION)
                                }
                            }
                        },
                    )
                }

            val body = response.bodyAsText()
            Log.d(TAG, "refreshAccount() status=${response.status} bodyLength=${body.length}")
            parseAccount(body)
        }.getOrElse { e ->
            Log.e(TAG, "refreshAccount() failed", e)
            null
        }

    private fun parseAccount(text: String): AccountInfo? {
        val root = json.parseToJsonElement(text).jsonObject

        val active =
            root.findObject("activeAccountHeaderRenderer")
                ?: return null

        val email =
            active["email"]
                ?.jsonObject
                ?.get("runs")
                ?.jsonArray
                ?.firstOrNull()
                ?.jsonObject
                ?.get("text")
                ?.jsonPrimitive
                ?.content
                ?: ""

        // Fallback to channelHandle if email is empty
        val channelHandle =
            if (email.isBlank()) {
                active["channelHandle"]
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.firstOrNull()
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content
                    ?: ""
            } else {
                ""
            }

        return AccountInfo(
            name =
                active["accountName"]
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.firstOrNull()
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content
                    ?: "",
            email = email.ifBlank { channelHandle },
            thumbnailUrl =
                active["accountPhoto"]
                    ?.jsonObject
                    ?.get("thumbnails")
                    ?.jsonArray
                    ?.lastOrNull()
                    ?.jsonObject
                    ?.get("url")
                    ?.jsonPrimitive
                    ?.content,
        )
    }

    private fun JsonObject.findObject(key: String): JsonObject? {
        this[key]?.jsonObject?.let { return it }

        values.forEach { element ->
            when {
                element is JsonObject -> {
                    element.findObject(key)?.let { return it }
                }

                element is JsonArray -> {
                    element.forEach { item ->
                        if (item is JsonObject) {
                            item.findObject(key)?.let { return it }
                        }
                    }
                }
            }
        }

        return null
    }

    private fun JsonElement.findObjects(key: String): List<JsonObject> {
        val results = mutableListOf<JsonObject>()

        fun visit(element: JsonElement) {
            when (element) {
                is JsonObject -> {
                    element[key]?.let { value ->
                        if (value is JsonObject) results += value
                    }
                    element.values.forEach(::visit)
                }

                is JsonArray -> {
                    element.forEach(::visit)
                }

                else -> {
                    Unit
                }
            }
        }
        visit(this)
        return results
    }

    private fun JsonElement.findFirstString(key: String): String? {
        when (this) {
            is JsonObject -> {
                this[key]?.let { value ->
                    runCatching { value.jsonPrimitive.content }.getOrNull()?.let { return it }
                }
                values.forEach { child -> child.findFirstString(key)?.let { return it } }
            }

            is JsonArray -> {
                forEach { child -> child.findFirstString(key)?.let { return it } }
            }

            else -> {
                Unit
            }
        }
        return null
    }

    private fun JsonObject.extractText(key: String): String? {
        val element = this[key] ?: return null
        val runs = (element as? JsonObject)?.get("runs") as? JsonArray
        return runs
            ?.joinToString("") { it.findFirstString("text").orEmpty() }
            ?.takeIf(String::isNotBlank)
            ?: element.findFirstString("text")
            ?: element.findFirstString("content")
    }

    private fun JsonElement.findFirstThumbnail(): String? {
        when (this) {
            is JsonObject -> {
                val thumbnails = this["thumbnails"] as? JsonArray
                thumbnails
                    ?.lastOrNull()
                    ?.findFirstString("url")
                    ?.let { return it }
                values.forEach { child -> child.findFirstThumbnail()?.let { return it } }
            }

            is JsonArray -> {
                forEach { child -> child.findFirstThumbnail()?.let { return it } }
            }

            else -> {
                Unit
            }
        }
        return null
    }

    private fun JsonElement.findTextRuns(): List<String> =
        when (this) {
            is JsonObject -> {
                val runs =
                    (this["runs"] as? JsonArray)
                        ?.mapNotNull { it.findFirstString("text") }
                        .orEmpty()
                runs.ifEmpty { values.flatMap { it.findTextRuns() } }
            }

            is JsonArray -> {
                flatMap { it.findTextRuns() }
            }

            else -> {
                emptyList()
            }
        }

    private fun String.parseDurationMs(): Long {
        val parts = split(':').mapNotNull(String::toLongOrNull)
        if (parts.size !in 2..3) return 0L
        return parts.fold(0L) { total, part -> total * 60L + part } * 1000L
    }

    private fun parseSearchSuggestions(text: String): List<String> =
        runCatching {
            json
                .parseToJsonElement(text)
                .findObjects("searchSuggestionRenderer")
                .mapNotNull { renderer ->
                    renderer["suggestion"]
                        ?.jsonObject
                        ?.get("runs")
                        ?.jsonArray
                        ?.joinToString("") {
                            it.jsonObject["text"]
                                ?.jsonPrimitive
                                ?.content
                                .orEmpty()
                        }?.takeIf(String::isNotBlank)
                }.distinct()
                .take(8)
        }.getOrElse { emptyList() }

    suspend fun reportPlaybackHistory(
        videoId: String,
        cookie: String,
        durationMs: Long,
        playbackTracking: PlayerResponse.PlaybackTracking?,
    ) {
        if (cookie.isBlank() || playbackTracking == null) return
        val playbackUrl = playbackTracking.videostatsPlaybackUrl?.baseUrl
        val watchtimeUrl = playbackTracking.videostatsWatchtimeUrl?.baseUrl
        val atrUrl = playbackTracking.atrUrl?.baseUrl
        if (playbackUrl.isNullOrBlank()) return

        val cpn = generateCpn()
        val sapisidHash = getSapisidHash(cookie)
        Log.d(TAG, "reportPlaybackHistory() videoId= cpn=")

        // Replace s.youtube.com with music.youtube.com for all tracking URLs
        val fixedPlaybackUrl = playbackUrl.replace("https://s.youtube.com", "https://music.youtube.com")
        val fixedWatchtimeUrl = watchtimeUrl?.replace("https://s.youtube.com", "https://music.youtube.com")
        val fixedAtrUrl = atrUrl?.replace("https://s.youtube.com", "https://music.youtube.com")

        // Step 1: Call videostatsPlaybackUrl (init playback)
        runCatching {
            client.get(fixedPlaybackUrl) {
                header("Cookie", cookie)
                if (sapisidHash.isNotBlank()) {
                    header("Authorization", sapisidHash)
                }
                header("X-Origin", "https://music.youtube.com")
                header("User-Agent", USER_AGENT)
                parameter("ver", "2")
                parameter("c", "WEB_REMIX")
                parameter("cpn", cpn)
            }
            Log.d(TAG, "reportPlaybackHistory() playback done for videoId=")
        }.onFailure { e ->
            Log.e(TAG, "reportPlaybackHistory() playback failed for videoId=", e)
        }

        // Step 2: Call videostatsWatchtimeUrl (first watchtime: 0 to 5.54)
        if (!fixedWatchtimeUrl.isNullOrBlank()) {
            runCatching {
                client.get(fixedWatchtimeUrl) {
                    header("Cookie", cookie)
                    if (sapisidHash.isNotBlank()) {
                        header("Authorization", sapisidHash)
                    }
                    header("X-Origin", "https://music.youtube.com")
                    header("User-Agent", USER_AGENT)
                    parameter("ver", "2")
                    parameter("c", "WEB_REMIX")
                    parameter("cpn", cpn)
                    parameter("st", "0")
                    parameter("et", "5.54")
                }
                Log.d(TAG, "reportPlaybackHistory() first watchtime done for videoId=")
            }.onFailure { e ->
                Log.e(TAG, "reportPlaybackHistory() first watchtime failed for videoId=", e)
            }
        }

        // Step 3: Call atrUrl (after track record)
        if (!fixedAtrUrl.isNullOrBlank()) {
            runCatching {
                client.post(fixedAtrUrl) {
                    header("Cookie", cookie)
                    if (sapisidHash.isNotBlank()) {
                        header("Authorization", sapisidHash)
                    }
                    header("X-Origin", "https://music.youtube.com")
                    header("User-Agent", USER_AGENT)
                    parameter("cpn", cpn)
                }
                Log.d(TAG, "reportPlaybackHistory() atr done for videoId=")
            }.onFailure { e ->
                Log.e(TAG, "reportPlaybackHistory() atr failed for videoId=", e)
            }
        }

        // Step 4: Call videostatsWatchtimeUrl again with full watchtime
        if (!fixedWatchtimeUrl.isNullOrBlank() && durationMs > 0) {
            val durationSec = (durationMs / 1000.0).toString()
            runCatching {
                client.get(fixedWatchtimeUrl) {
                    header("Cookie", cookie)
                    if (sapisidHash.isNotBlank()) {
                        header("Authorization", sapisidHash)
                    }
                    header("X-Origin", "https://music.youtube.com")
                    header("User-Agent", USER_AGENT)
                    parameter("ver", "2")
                    parameter("c", "WEB_REMIX")
                    parameter("cpn", cpn)
                    parameter("st", "0,5.54")
                    parameter("et", "5.54,")
                }
                Log.d(TAG, "reportPlaybackHistory() full watchtime done for videoId=")
            }.onFailure { e ->
                Log.e(TAG, "reportPlaybackHistory() full watchtime failed for videoId=", e)
            }
        }

        Log.d(TAG, "reportPlaybackHistory() completed for videoId=")
    }

    private fun generateCpn(): String {
        val chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
        return buildString(16) {
            repeat(16) {
                append(chars.random())
            }
        }
    }

    suspend fun addToLiked(
        videoId: String,
        cookie: String,
    ): Boolean {
        if (cookie.isBlank()) return false
        return runCatching {
            val sapisidHash = getSapisidHash(cookie)
            val body =
                buildJsonObject {
                    putJsonObject("context") {
                        putJsonObject("client") {
                            put("clientName", CLIENT_NAME)
                            put("clientVersion", CLIENT_VERSION)
                        }
                    }
                    putJsonObject("target") {
                        put("videoId", videoId)
                    }
                }.toString()

            val response =
                client.post("https://music.youtube.com/youtubei/v1/like/like?prettyPrint=false") {
                    header("Cookie", cookie)
                    if (sapisidHash.isNotBlank()) {
                        header("Authorization", sapisidHash)
                    }
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-AuthUser", "0")
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("User-Agent", USER_AGENT)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(body)
                }

            Log.d(TAG, "addToLiked() videoId=$videoId status=${response.status}")
            response.status.value in 200..299
        }.getOrElse { e ->
            Log.e(TAG, "addToLiked() failed for videoId=$videoId", e)
            false
        }
    }

    suspend fun removeFromLiked(
        videoId: String,
        cookie: String,
    ): Boolean {
        if (cookie.isBlank()) return false
        return runCatching {
            val sapisidHash = getSapisidHash(cookie)
            val body =
                buildJsonObject {
                    putJsonObject("context") {
                        putJsonObject("client") {
                            put("clientName", CLIENT_NAME)
                            put("clientVersion", CLIENT_VERSION)
                        }
                    }
                    putJsonObject("target") {
                        put("videoId", videoId)
                    }
                }.toString()

            val response =
                client.post("https://music.youtube.com/youtubei/v1/like/removelike?prettyPrint=false") {
                    header("Cookie", cookie)
                    if (sapisidHash.isNotBlank()) {
                        header("Authorization", sapisidHash)
                    }
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-AuthUser", "0")
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("User-Agent", USER_AGENT)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(body)
                }

            Log.d(TAG, "removeFromLiked() videoId=$videoId status=${response.status}")
            response.status.value in 200..299
        }.getOrElse { e ->
            Log.e(TAG, "removeFromLiked() failed for videoId=$videoId", e)
            false
        }
    }

    suspend fun isVideoLiked(
        videoId: String,
        cookie: String,
    ): Boolean {
        if (cookie.isBlank()) return false
        return runCatching {
            val library = getLibrary("US").getOrNull() ?: return false
            val likedMusic = library.likedMusic ?: return false
            val playlist = getPlaylist(likedMusic.browseId ?: likedMusic.id, "US").getOrNull() ?: return false
            playlist.songs.any { it.videoId == videoId }
        }.getOrElse { e ->
            Log.e(TAG, "isVideoLiked() failed for videoId=$videoId", e)
            false
        }
    }

    companion object {
        const val TAG = "YtmRepo"
        const val CLIENT_NAME = "WEB_REMIX"
        const val CLIENT_VERSION = "1.20260304.03.00"
        const val USER_AGENT =
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) io.stillhq.swai.com.microsoft.teams/0.0 Chrome/142.0.7444.235 Safari/537.36"
        const val BROWSE_URL = "https://music.youtube.com/youtubei/v1/browse"
        const val SEARCH_URL = "https://music.youtube.com/youtubei/v1/search"
        const val ACCOUNT_MENU_URL = "https://music.youtube.com/youtubei/v1/account/account_menu"
        const val HOME_BROWSE_ID = "FEmusic_home"
        const val FE_MUSIC_LIKED_PLAYLISTS = "FEmusic_liked_playlists"
        const val FE_MUSIC_MIXED_FOR_YOU = "FEmusic_mixed_for_you"
        const val FE_MUSIC_HISTORY = "FEmusic_history"
        val YEAR_REGEX = Regex("""\b(?:19|20)\d{2}\b""")
    }
}
