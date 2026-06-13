package me.ayra.music.ytm

import android.content.Context
import android.util.Log
import io.ktor.client.HttpClient
import io.ktor.client.engine.android.Android
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.request.header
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
import java.security.MessageDigest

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
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody(HOME_BROWSE_ID, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getHome() countryCode=$countryCode sapisidHash=${sapisidHash.take(30)}...")
            Log.d(TAG, "getHome() cookie=${cookie.take(80)}...${cookie.takeLast(20)} (${cookie.length} chars)")
            Log.d(TAG, "getHome() request body: $bodyStr")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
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
            Log.d(TAG, "search() request body: $bodyStr")

            val response =
                client.post(SEARCH_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "search() response status=$status bodyLength=${text.length}")
            Log.d(TAG, "search() response preview: ${text.take(500)}")

            if (status.value != 200) {
                Log.e(TAG, "search() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parseSearchResponse(text)
            Log.d(TAG, "search() parsed: songs=${result.songs.size} albums=${result.albums.size} artists=${result.artists.size} playlists=${result.playlists.size}")
            result
        }

    suspend fun getLibrary(countryCode: String): Result<YtmLibraryResult> =
        runCatching {
            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody("VLwl", countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getLibrary() countryCode=$countryCode")
            Log.d(TAG, "getLibrary() request body: $bodyStr")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    contentType(ContentType.Application.Json)
                    setBody(bodyStr)
                }

            val status = response.status
            val text = response.bodyAsText()
            Log.d(TAG, "getLibrary() response status=$status bodyLength=${text.length}")
            Log.d(TAG, "getLibrary() response preview: ${text.take(500)}")

            if (status.value != 200) {
                Log.e(TAG, "getLibrary() HTTP ${status.value}: ${text.take(1000)}")
            }

            val result = parseLibraryResponse(text)
            Log.d(TAG, "getLibrary() parsed: playlists=${result.playlists.size} likedMusic=${result.likedMusic != null} mixes=${result.mixes.size}")
            result
        }

    suspend fun getPlaylist(
        browseId: String,
        countryCode: String,
    ): Result<List<YtmSong>> =
        runCatching {
            val cookie = getActiveCookie()
            val sapisidHash = getSapisidHash(cookie)
            val body = buildBrowseBody(browseId, countryCode)
            val bodyStr = body.toString()

            Log.d(TAG, "getPlaylist() browseId=$browseId countryCode=$countryCode")

            val response =
                client.post(BROWSE_URL) {
                    header("Cookie", cookie)
                    header("Authorization", sapisidHash)
                    header("X-Origin", "https://music.youtube.com")
                    header("X-Goog-Visitor-Id", getVisitorId())
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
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
            Log.d(TAG, "getPlaylist() parsed: ${result.size} songs")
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
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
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

    private fun getActiveCookie(): String {
        val account = accountRepository.getSelectedAccount()
        val cookie = account?.cookie.orEmpty()
        Log.d(TAG, "getActiveCookie() account=${account?.email ?: "none"} cookieLength=${cookie.length}")
        return cookie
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
        val result = "SAPISIDHASH ${timestamp}_$hash"
        Log.d(TAG, "getSapisidHash() SAPISID=${sapisid.take(10)}... hash=${result.take(30)}...")
        return result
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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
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

        val tabsArr = singleColObj?.get("tabs")?.jsonArray
            ?: twoColObj?.get("tabs")?.jsonArray
        Log.d(TAG, "  tabs array size: ${tabsArr?.size}")
        val firstTab = tabsArr?.getOrNull(0)?.jsonObject
        Log.d(TAG, "  firstTab keys: ${firstTab?.keys?.joinToString()}")
        val tabRenderer = firstTab?.get("tabRenderer")?.jsonObject
        Log.d(TAG, "  tabRenderer keys: ${tabRenderer?.keys?.joinToString()}")
        val tabContent = tabRenderer?.get("content")?.jsonObject
        Log.d(TAG, "  tabContent keys: ${tabContent?.keys?.joinToString()}")

        val sectionContents = tabContent?.get("richGridRenderer")?.jsonObject?.get("contents")?.jsonArray
            ?: tabContent?.get("sectionListRenderer")?.jsonObject?.get("contents")?.jsonArray
        Log.d(TAG, "  sectionContents size: ${sectionContents?.size}")

        if (sectionContents == null) {
            Log.w(TAG, "parseHomeResponse() sectionContents is null, dumping full response (first 3000):")
            Log.w(TAG, text.take(3000))
            return YtmHomeResult()
        }

        Log.d(TAG, "parseHomeResponse() found ${sectionContents.size} sections")

        val sectionListRenderer = tabContent?.get("sectionListRenderer")?.jsonObject
        val continuation = sectionListRenderer?.get("continuations")?.jsonArray?.getOrNull(0)?.jsonObject
            ?.get("nextContinuationData")?.jsonObject?.get("continuation")?.jsonPrimitive?.content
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
                    val title = richShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                    val shelfItems = richShelf["contents"]?.jsonArray ?: emptyList()
                    val parsedItems = shelfItems.mapNotNull { parseRichItemContent(it.jsonObject?.get("richItemRenderer")?.jsonObject?.get("content")?.jsonObject) }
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
                val title = musicCarousel["header"]?.jsonObject?.get("musicCarouselShelfBasicHeaderRenderer")?.jsonObject?.get("title")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                val items = parseCarouselItems(musicCarousel)
                Log.d(TAG, "  section[$index] musicCarousel '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }

            val musicShelf = renderer["musicShelfRenderer"]?.jsonObject
            if (musicShelf != null) {
                val title = musicShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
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
                    header("X-YouTube-Client-Name", "1")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
            Log.e(TAG, "parseContinuationResponse() JSON parse failed: ${e.message}")
            return YtmHomeResult()
        }

        val sectionListCont = root["continuationContents"]?.jsonObject?.get("sectionListContinuation")?.jsonObject
        if (sectionListCont == null) {
            Log.w(TAG, "parseContinuationResponse() no sectionListContinuation found")
            return YtmHomeResult()
        }

        val contents = sectionListCont["contents"]?.jsonArray
        val nextContinuation = sectionListCont["continuations"]?.jsonArray?.getOrNull(0)?.jsonObject
            ?.get("nextContinuationData")?.jsonObject?.get("continuation")?.jsonPrimitive?.content

        Log.d(TAG, "parseContinuationResponse() sections=${contents?.size} nextCont=${nextContinuation?.take(60)}...")

        val shelves = mutableListOf<YtmShelf>()
        contents?.forEachIndexed { index, section ->
            val renderer = section.jsonObject

            val musicCarousel = renderer["musicCarouselShelfRenderer"]?.jsonObject
            if (musicCarousel != null) {
                val title = musicCarousel["header"]?.jsonObject?.get("musicCarouselShelfBasicHeaderRenderer")?.jsonObject?.get("title")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
                val items = parseCarouselItems(musicCarousel)
                Log.d(TAG, "  cont section[$index] musicCarousel '$title': ${items.size} items")
                if (title.isNotBlank() && items.isNotEmpty()) {
                    shelves.add(YtmShelf(title = title, items = items))
                }
            }

            val musicShelf = renderer["musicShelfRenderer"]?.jsonObject
            if (musicShelf != null) {
                val title = musicShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
            Log.e(TAG, "parseSearchResponse() JSON parse failed: ${e.message}")
            return YtmSearchResult()
        }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseSearchResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return YtmSearchResult()
        }

        val contents =
            root["contents"]?.jsonObject
                ?.get("twoColumnSearchResultsRenderer")?.jsonObject
                ?.get("primaryContents")?.jsonObject
                ?.get("sectionListRenderer")?.jsonObject
                ?.get("contents")?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parseSearchResponse() could not navigate to search contents")
            return YtmSearchResult()
        }

        Log.d(TAG, "parseSearchResponse() found ${contents.size} sections")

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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
            Log.e(TAG, "parseLibraryResponse() JSON parse failed: ${e.message}")
            return YtmLibraryResult()
        }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseLibraryResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return YtmLibraryResult()
        }

        val contents =
            root["contents"]?.jsonObject
                ?.get("singleColumnBrowseResultsRenderer")?.jsonObject
                ?.get("tabs")?.jsonArray
                ?.getOrNull(0)?.jsonObject
                ?.get("tabRenderer")?.jsonObject
                ?.get("content")?.jsonObject
                ?.get("sectionListRenderer")?.jsonObject
                ?.get("contents")?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parseLibraryResponse() could not navigate to library contents")
            return YtmLibraryResult()
        }

        Log.d(TAG, "parseLibraryResponse() found ${contents.size} sections")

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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
            Log.e(TAG, "parsePlaylistResponse() JSON parse failed: ${e.message}")
            return emptyList()
        }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parsePlaylistResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return emptyList()
        }

        val contents =
            root["contents"]?.jsonObject
                ?.get("twoColumnBrowseResultsRenderer")?.jsonObject
                ?.get("tabs")?.jsonArray
                ?.getOrNull(0)?.jsonObject
                ?.get("tabRenderer")?.jsonObject
                ?.get("content")?.jsonObject
                ?.get("sectionListRenderer")?.jsonObject
                ?.get("contents")?.jsonArray
                ?.getOrNull(0)?.jsonObject
                ?.get("musicPlaylistShelfRenderer")?.jsonObject
                ?.get("contents")?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parsePlaylistResponse() could not navigate to playlist contents")
            return emptyList()
        }

        Log.d(TAG, "parsePlaylistResponse() found ${contents.size} items")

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
        val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
            Log.e(TAG, "parseArtistResponse() JSON parse failed: ${e.message}")
            return emptyList()
        }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parseArtistResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
            return emptyList()
        }

        val contents =
            root["contents"]?.jsonObject
                ?.get("twoColumnBrowseResultsRenderer")?.jsonObject
                ?.get("tabs")?.jsonArray
                ?.getOrNull(0)?.jsonObject
                ?.get("tabRenderer")?.jsonObject
                ?.get("content")?.jsonObject
                ?.get("sectionListRenderer")?.jsonObject
                ?.get("contents")?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parseArtistResponse() could not navigate to artist contents")
            return emptyList()
        }

        Log.d(TAG, "parseArtistResponse() found ${contents.size} sections")

        val shelves = mutableListOf<YtmShelf>()
        contents.forEach { section ->
            val musicShelf = section.jsonObject?.get("musicShelfRenderer")?.jsonObject ?: return@forEach
            val title = musicShelf["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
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

        val title = lockup["metadata"]?.jsonObject
            ?.get("lockupMetadataViewModel")?.jsonObject
            ?.get("title")?.jsonObject
            ?.get("content")?.jsonPrimitive?.content ?: ""

        val subtitle = lockup["metadata"]?.jsonObject
            ?.get("lockupMetadataViewModel")?.jsonObject
            ?.get("metadata")?.jsonObject
            ?.get("contentMetadataViewModel")?.jsonObject
            ?.get("metadataRows")?.jsonArray?.getOrNull(0)?.jsonObject
            ?.get("metadataParts")?.jsonArray?.getOrNull(0)?.jsonObject
            ?.get("text")?.jsonObject
            ?.get("content")?.jsonPrimitive?.content ?: ""

        val thumbnail = lockup["contentImage"]?.jsonObject
            ?.get("collectionThumbnailViewModel")?.jsonObject
            ?.get("primaryThumbnail")?.jsonObject
            ?.get("thumbnailViewModel")?.jsonObject
            ?.get("image")?.jsonObject
            ?.get("sources")?.jsonArray?.getOrNull(0)?.jsonObject
            ?.get("url")?.jsonPrimitive?.content

        val videoId = lockup["itemPlayback"]?.jsonObject
            ?.get("inlinePlayerData")?.jsonObject
            ?.get("onSelect")?.jsonObject
            ?.get("innertubeCommand")?.jsonObject
            ?.get("watchEndpoint")?.jsonObject
            ?.get("videoId")?.jsonPrimitive?.content

        val playlistId = lockup["itemPlayback"]?.jsonObject
            ?.get("inlinePlayerData")?.jsonObject
            ?.get("onSelect")?.jsonObject
            ?.get("innertubeCommand")?.jsonObject
            ?.get("watchEndpoint")?.jsonObject
            ?.get("playlistId")?.jsonPrimitive?.content

        return when {
            contentType?.contains("PLAYLIST") == true && !playlistId.isNullOrBlank() ->
                YtmItem.Playlist(YtmPlaylist(id = playlistId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = playlistId))
            !videoId.isNullOrBlank() ->
                YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            !contentId.isNullOrBlank() && contentType?.contains("ALBUM") == true ->
                YtmItem.Album(YtmAlbum(id = contentId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = contentId))
            !contentId.isNullOrBlank() && contentType?.contains("ARTIST") == true ->
                YtmItem.Artist(YtmArtist(id = contentId, name = title, thumbnailUrl = thumbnail, browseId = contentId))
            !contentId.isNullOrBlank() ->
                YtmItem.Playlist(YtmPlaylist(id = contentId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = contentId))
            else -> null
        }
    }

    private fun parseMusicResponsiveItem(renderer: JsonObject): YtmItem? {
        val flexColumns = renderer["flexColumns"]?.jsonArray ?: return null
        val title = flexColumns.getOrNull(0)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
        val subtitle = flexColumns.getOrNull(1)?.jsonObject?.get("musicResponsiveListItemFlexColumnRenderer")?.jsonObject?.get("text")?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
        val thumbnail = renderer["thumbnail"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
        val videoId = renderer["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content
        val browseId = renderer["overlay"]?.jsonObject?.get("musicItemThumbnailOverlayRenderer")?.jsonObject?.get("content")?.jsonObject?.get("musicPlayButtonRenderer")?.jsonObject?.get("playNavigationEndpoint")?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

        return when {
            videoId != null -> YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            browseId?.startsWith("MPRE") == true -> YtmItem.Album(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
            browseId?.startsWith("UC") == true -> YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
            browseId != null -> YtmItem.Playlist(YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
            else -> null
        }
    }

    private fun parseMusicTwoRowItem(renderer: JsonObject): YtmItem? {
        val title = renderer["title"]?.jsonObject?.get("runs")?.jsonArray?.getOrNull(0)?.jsonObject?.get("text")?.jsonPrimitive?.content ?: ""
        val subtitle = renderer["subtitle"]?.jsonObject?.get("runs")?.jsonArray?.joinToString("") { it.jsonObject["text"]?.jsonPrimitive?.content ?: "" } ?: ""
        val thumbnail = renderer["thumbnailRenderer"]?.jsonObject?.get("musicThumbnailRenderer")?.jsonObject?.get("thumbnail")?.jsonObject?.get("thumbnails")?.jsonArray?.lastOrNull()?.jsonObject?.get("url")?.jsonPrimitive?.content
        val videoId = renderer["navigationEndpoint"]?.jsonObject?.get("watchEndpoint")?.jsonObject?.get("videoId")?.jsonPrimitive?.content
        val browseId = renderer["navigationEndpoint"]?.jsonObject?.get("browseEndpoint")?.jsonObject?.get("browseId")?.jsonPrimitive?.content

        return when {
            videoId != null -> YtmItem.Song(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            browseId?.startsWith("MPRE") == true -> YtmItem.Album(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
            browseId?.startsWith("UC") == true -> YtmItem.Artist(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
            browseId != null -> YtmItem.Playlist(YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
            else -> null
        }
    }

    fun close() {
        client.close()
    }

    companion object {
        const val TAG = "YtmRepo"
        const val CLIENT_NAME = "WEB_REMIX"
        const val CLIENT_VERSION = "1.20260304.03.00"
        const val BROWSE_URL = "https://music.youtube.com/youtubei/v1/browse"
        const val SEARCH_URL = "https://music.youtube.com/youtubei/v1/search"
        const val HOME_BROWSE_ID = "FEmusic_home"
    }
}
