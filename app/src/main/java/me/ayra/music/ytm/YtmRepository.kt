package me.ayra.music.ytm

import android.content.Context
import android.util.Log
import io.ktor.client.HttpClient
import io.ktor.client.call.body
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
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import java.security.MessageDigest
import java.util.regex.Pattern
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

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

            Log.d(TAG, "getHome() countryCode=$countryCode sapisidHash=${sapisidHash.take(30)}...")
            Log.d(TAG, "getHome() cookie=${cookie.take(80)}...${cookie.takeLast(20)} (${cookie.length} chars)")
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
            Log.d(TAG, "search() request body: $bodyStr")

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
            Log.d(TAG, "search() response preview: ${text.take(500)}")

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
                    header("X-YouTube-Client-Name", "67")
                    header("X-YouTube-Client-Version", CLIENT_VERSION)
                    header("Referer", "https://music.youtube.com/")
                    header("Origin", "https://music.youtube.com")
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
            Log.d(
                TAG,
                "getLibrary() parsed: playlists=${result.playlists.size} likedMusic=${result.likedMusic != null} mixes=${result.mixes.size}",
            )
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

        val contents =
            root["contents"]
                ?.jsonObject
                ?.get("twoColumnSearchResultsRenderer")
                ?.jsonObject
                ?.get("primaryContents")
                ?.jsonObject
                ?.get("sectionListRenderer")
                ?.jsonObject
                ?.get("contents")
                ?.jsonArray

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
                        musicResponsive["thumbnail"]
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
                    val navigationEndpoint =
                        musicResponsive["overlay"]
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
                            ?.get("playNavigationEndpoint")
                            ?.jsonObject
                            ?.get("watchEndpoint")
                            ?.jsonObject
                    val videoId = navigationEndpoint?.get("videoId")?.jsonPrimitive?.content
                    val browseId =
                        navigationEndpoint
                            ?.get("browseEndpoint")
                            ?.jsonObject
                            ?.get("browseId")
                            ?.jsonPrimitive
                            ?.content

                    if (videoId != null) {
                        songs.add(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
                    } else if (browseId?.startsWith("MPRE") == true) {
                        albums.add(YtmAlbum(id = browseId, title = title, artist = subtitle, thumbnailUrl = thumbnail, browseId = browseId))
                    } else if (browseId?.startsWith("UC") == true) {
                        artists.add(YtmArtist(id = browseId, name = title, thumbnailUrl = thumbnail, browseId = browseId))
                    } else if (browseId != null) {
                        playlists.add(
                            YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId),
                        )
                    }
                }
            }
        }

        return YtmSearchResult(songs = songs, albums = albums, artists = artists, playlists = playlists)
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

        val contents =
            root["contents"]
                ?.jsonObject
                ?.get("singleColumnBrowseResultsRenderer")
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

                if (browseId != null) {
                    val playlist =
                        YtmPlaylist(id = browseId, title = title, subtitle = subtitle, thumbnailUrl = thumbnail, browseId = browseId)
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
        val root =
            runCatching { json.parseToJsonElement(text).jsonObject }.getOrElse { e ->
                Log.e(TAG, "parsePlaylistResponse() JSON parse failed: ${e.message}")
                return emptyList()
            }

        if (root.containsKey("error")) {
            val error = root["error"]?.jsonObject
            Log.e(TAG, "parsePlaylistResponse() API error: ${error?.get("message")?.jsonPrimitive?.content}")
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
                ?.getOrNull(0)
                ?.jsonObject
                ?.get("musicPlaylistShelfRenderer")
                ?.jsonObject
                ?.get("contents")
                ?.jsonArray

        if (contents == null) {
            Log.w(TAG, "parsePlaylistResponse() could not navigate to playlist contents")
            return emptyList()
        }

        Log.d(TAG, "parsePlaylistResponse() found ${contents.size} items")

        val songs = mutableListOf<YtmSong>()
        contents.forEach { item ->
            val musicItem = item.jsonObject?.get("musicResponsiveListItemRenderer")?.jsonObject ?: return@forEach
            val flexColumns = musicItem["flexColumns"]?.jsonArray ?: return@forEach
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

            if (videoId != null) {
                songs.add(YtmSong(id = videoId, title = title, artist = subtitle, thumbnailUrl = thumbnail, videoId = videoId))
            }
        }
        return songs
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
        val title =
            flexColumns
                .getOrNull(
                    0,
                )?.jsonObject
                ?.get(
                    "musicResponsiveListItemFlexColumnRenderer",
                )?.jsonObject
                ?.get("text")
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
            renderer["overlay"]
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
                ?.get("playNavigationEndpoint")
                ?.jsonObject
                ?.get("watchEndpoint")
                ?.jsonObject
                ?.get("videoId")
                ?.jsonPrimitive
                ?.content
        val browseId =
            renderer["overlay"]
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
                ?.get("playNavigationEndpoint")
                ?.jsonObject
                ?.get("watchEndpoint")
                ?.jsonObject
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

    private val poTokenChallengeRequestKey = "O43z0dpjhgX20SCx4KAo"

    private suspend fun createPoTokenChallenge(): String? =
        runCatching {
            val response =
                client.post("https://jnn-pa.googleapis.com/\$rpc/google.internal.waa.v1.Waa/Create") {
                    header("accept", "*/*")
                    header("content-type", "application/json+protobuf")
                    header("origin", "https://www.youtube.com")
                    header("referer", "https://www.youtube.com/")
                    header("x-goog-api-key", "AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw")
                    header("x-user-agent", "grpc-web-javascript/0.1")
                    header(
                        "User-Agent",
                        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                    )
                    setBody("[\"$poTokenChallengeRequestKey\"]")
                }
            val body = response.bodyAsText()
            Log.d(TAG, "createPoTokenChallenge() body=${body.take(200)}")
            json
                .parseToJsonElement(body)
                .jsonArray
                .getOrNull(1)
                ?.jsonPrimitive
                ?.content
        }.getOrElse { e ->
            Log.e(TAG, "createPoTokenChallenge() failed", e)
            null
        }

    private suspend fun generatePoToken(challenge: String): String? =
        runCatching {
            val response =
                client.post("https://jnn-pa.googleapis.com/\$rpc/google.internal.waa.v1.Waa/GenerateIT") {
                    header("accept", "*/*")
                    header("content-type", "application/json+protobuf")
                    header("origin", "https://www.youtube.com")
                    header("referer", "https://www.youtube.com/")
                    header("x-goog-api-key", "AIzaSyDyT5W0Jh49F30Pqqtyfdf7pDLFKLJoAnw")
                    header("x-user-agent", "grpc-web-javascript/0.1")
                    header(
                        "User-Agent",
                        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                    )
                    setBody("[\"$poTokenChallengeRequestKey\", \"$challenge\"]")
                }
            val body = response.bodyAsText()
            Log.d(TAG, "generatePoToken() body=${body.take(200)}")
            json
                .parseToJsonElement(body)
                .jsonArray
                .getOrNull(3)
                ?.jsonPrimitive
                ?.content
        }.getOrElse { e ->
            Log.e(TAG, "generatePoToken() failed", e)
            null
        }

    private suspend fun getPoToken(): String? {
        val challenge = createPoTokenChallenge() ?: return null
        return generatePoToken(challenge)
    }

    private fun getSignatureTimestamp(): Int {
        val now = java.time.Instant.now()
        val epoch = java.time.Instant.parse("1970-01-01T00:00:00Z")
        return ((now.epochSecond - epoch.epochSecond) / 86400).toInt()
    }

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
            val poToken = getPoToken()
            Log.d(TAG, "player() videoId=$videoId signatureTimestamp=$signatureTimestamp poToken=${poToken?.take(20)}...")

            val iosResult = playerIos(videoId, cookie, sapisidHash, signatureTimestamp, poToken)
            val iosResponse = iosResult.getOrNull()
            if (iosResponse?.streamingData != null && iosResponse.playabilityStatus?.status == "OK") {
                val hasDirectUrl = iosResponse.streamingData.adaptiveFormats.any { !it.url.isNullOrBlank() }
                if (hasDirectUrl) {
                    Log.d(TAG, "player() IOS success formats=${iosResponse.streamingData.adaptiveFormats.size}")
                    return@runCatching iosResponse
                }
                Log.d(TAG, "player() IOS has formats but no direct URLs")
            } else {
                Log.d(TAG, "player() IOS failed status=${iosResponse?.playabilityStatus?.status}")
            }

            val androidResult = playerAndroidMusic(videoId, cookie, sapisidHash, poToken)
            val androidResponse = androidResult.getOrNull()
            if (androidResponse?.streamingData != null && androidResponse.playabilityStatus?.status == "OK") {
                val hasDirectUrl = androidResponse.streamingData.adaptiveFormats.any { !it.url.isNullOrBlank() }
                if (hasDirectUrl) {
                    Log.d(TAG, "player() ANDROID_MUSIC success formats=${androidResponse.streamingData.adaptiveFormats.size}")
                    return@runCatching androidResponse
                }
                Log.d(TAG, "player() ANDROID_MUSIC has formats but no direct URLs, trying WEB_REMIX")
            } else {
                Log.d(TAG, "player() ANDROID_MUSIC failed status=${androidResponse?.playabilityStatus?.status}")
            }

            playerWebRemix(videoId, cookie, sapisidHash, signatureTimestamp, poToken)
        }

    private suspend fun playerAndroidMusic(
        videoId: String,
        cookie: String,
        sapisidHash: String,
        poToken: String?,
    ): Result<PlayerResponse> =
        runCatching {
            val body =
                buildJsonObject {
                    putJsonObject("context") {
                        putJsonObject("client") {
                            put("clientName", "ANDROID_MUSIC")
                            put("clientVersion", "7.27.52")
                            put("osName", "Android")
                            put("osVersion", "11")
                            put("hl", "en")
                        }
                    }
                    put("videoId", videoId)
                    put("contentCheckOk", true)
                    put("racyCheckOk", true)
                }.toString()

            val response =
                client.post("https://music.youtube.com/youtubei/v1/player?prettyPrint=false&key=AIzaSyAOghZGza2MQSZkY_zfZ370N-PUdXEo8AI") {
                    header("Cookie", cookie)
                    header("User-Agent", "com.google.android.apps.youtube.music/7.27.52 (Linux; U; Android 11) gzip")
                    header("X-Origin", "https://music.youtube.com")
                    contentType(ContentType.Application.Json)
                    setBody(body)
                }

            val respBody = response.bodyAsText()
            Log.d(TAG, "playerAndroidMusic() status=${response.status} body=${respBody.take(300)}")
            parsePlayerResponse(respBody, videoId)
        }

    private suspend fun playerIos(
        videoId: String,
        cookie: String,
        sapisidHash: String,
        signatureTimestamp: Int,
        poToken: String?,
    ): Result<PlayerResponse> =
        runCatching {
            val body =
                buildJsonObject {
                    putJsonObject("context") {
                        putJsonObject("client") {
                            put("clientName", "IOS")
                            put("clientVersion", "19.45.4")
                            put("deviceMake", "Apple")
                            put("deviceModel", "iPhone16,2")
                            put("hl", "en")
                            put("osName", "iPhone")
                            put("osVersion", "17.5.1.21F90")
                            put("timeZone", "UTC")
                            put("userAgent", "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)")
                        }
                    }
                    put("videoId", videoId)
                    put("contentCheckOk", true)
                    put("racyCheckOk", true)
                    if (poToken != null) {
                        putJsonObject("serviceIntegrityDimensions") {
                            put("poToken", poToken)
                        }
                    }
                }.toString()

            val response =
                client.post("https://www.youtube.com/youtubei/v1/player?prettyPrint=false") {
                    header("accept", "application/json")
                    header("Host", "www.youtube.com")
                    header("Origin", "https://www.youtube.com")
                    header("Sec-Fetch-Mode", "navigate")
                    header("Set-Cookie", cookie)
                    header("X-Goog-Visitor-Id", "")
                    header("X-YouTube-Client-Name", "5")
                    header("X-YouTube-Client-Version", "19.45.4")
                    header("User-Agent", "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)")
                    contentType(ContentType.Application.Json)
                    setBody(body)
                }

            val respBody = response.bodyAsText()
            Log.d(TAG, "playerIos() status=${response.status} body=${respBody.take(500)}")
            parsePlayerResponse(respBody, videoId)
        }

    private suspend fun playerWebRemix(
        videoId: String,
        cookie: String,
        sapisidHash: String,
        signatureTimestamp: Int,
        poToken: String?,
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
                if (poToken != null) {
                    putJsonObject("serviceIntegrityDimensions") {
                        put("poToken", poToken)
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
                                signatureCipher = obj["signatureCipher"]?.jsonPrimitive?.content,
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
                )
            }

        val result =
            PlayerResponse(
                playabilityStatus = playabilityStatus,
                streamingData = streamingData,
                videoDetails = videoDetails,
            )

        if (result.playabilityStatus?.status == "OK") {
            Log.d(TAG, "player() OK formats=${result.streamingData?.adaptiveFormats?.size}")
        } else {
            Log.w(TAG, "player() status=${result.playabilityStatus?.status} reason=${result.playabilityStatus?.reason}")
        }
        return result
    }

    fun resolveAudioUrls(playerResponse: PlayerResponse): List<String> {
        val formats = playerResponse.streamingData?.adaptiveFormats ?: return emptyList()
        val audioFormats =
            formats.filter { f ->
                f.isAudio && (!f.url.isNullOrBlank() || !f.signatureCipher.isNullOrBlank())
            }
        val sorted = audioFormats.sortedByDescending { it.bitrate }
        val preferred = sorted.filter { it.mimeType.contains("opus") || it.mimeType.contains("mp4a") }
        return (preferred.ifEmpty { sorted }).mapNotNull { extractUrl(it) }
    }

    suspend fun resolveAudioUrlsForVideo(
        playerResponse: PlayerResponse,
        videoId: String,
    ): List<String> {
        val formats = playerResponse.streamingData?.adaptiveFormats ?: return emptyList()
        val hasSignatureCipher = formats.any { !it.signatureCipher.isNullOrBlank() }
        if (hasSignatureCipher) {
            Log.d(TAG, "resolveAudioUrlsForVideo() signatureCipher detected, initializing decoder")
            initSignatureDecoder(videoId)
        }
        return resolveAudioUrls(playerResponse)
    }

    private fun extractUrl(format: PlayerResponse.StreamingData.Format): String? {
        if (!format.url.isNullOrBlank()) return format.url
        if (format.signatureCipher.isNullOrBlank()) return null
        return SignatureDecoder.decipher(format.signatureCipher)
    }

    suspend fun initSignatureDecoder(videoId: String) {
        withContext(Dispatchers.IO) {
            try {
                val pageUrl = "https://www.youtube.com/watch?v=$videoId"
                val conn = java.net.URL(pageUrl).openConnection() as java.net.HttpURLConnection
                val html = conn.inputStream.bufferedReader().readText()
                conn.disconnect()
                val pattern = Pattern.compile("/s/player/([\\w-]+)/player_ias\\.vflset/en_US/base\\.js")
                val matcher = pattern.matcher(html)
                if (matcher.find()) {
                    val playerJsUrl = "https://www.youtube.com/s/player/${matcher.group(1)}/player_ias.vflset/en_US/base.js"
                    SignatureDecoder.ensureInitialized(playerJsUrl)
                }
            } catch (e: Exception) {
                Log.e(TAG, "initSignatureDecoder failed: ${e.message}")
            }
        }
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
                    ?: "YouTube User",
            email =
                active["email"]
                    ?.jsonObject
                    ?.get("runs")
                    ?.jsonArray
                    ?.firstOrNull()
                    ?.jsonObject
                    ?.get("text")
                    ?.jsonPrimitive
                    ?.content
                    ?: "",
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

    companion object {
        const val TAG = "YtmRepo"
        const val CLIENT_NAME = "WEB_REMIX"
        const val CLIENT_VERSION = "1.20000101"
        const val USER_AGENT =
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        const val BROWSE_URL = "https://music.youtube.com/youtubei/v1/browse"
        const val SEARCH_URL = "https://music.youtube.com/youtubei/v1/search"
        const val ACCOUNT_MENU_URL = "https://music.youtube.com/youtubei/v1/account/account_menu"
        const val HOME_BROWSE_ID = "FEmusic_home"
    }
}
