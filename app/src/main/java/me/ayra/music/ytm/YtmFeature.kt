package me.ayra.music.ytm

import android.content.Context
import android.util.Log
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.PlayCircle
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeStyle
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import me.ayra.music.BuildConfig
import me.ayra.music.LibraryState
import me.ayra.music.MINI_PLAYER_HEIGHT
import me.ayra.music.PlaylistGroup
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.ui.home.FANCY_TAB_CONTENT_ALPHA
import me.ayra.music.ui.navigation.MainRoute
import me.ayra.music.ui.player.AlbumArt
import me.ayra.music.util.AppEvents

object YtmFeature {
    const val QUALITY_AUTO = "Auto"
    const val QUALITY_HIGH = "High"
    const val QUALITY_MEDIUM = "Medium"
    const val QUALITY_LOW = "Low"
    const val VIDEO_QUALITY_1080P = "1080p"
    const val VIDEO_QUALITY_720P = "720p"
    const val VIDEO_QUALITY_480P = "480p"
    const val COUNTRY_US = "US"
    const val COUNTRY_ID = "ID"
    const val COUNTRY_JP = "JP"

    val isAvailable: Boolean
        get() = BuildConfig.IS_YTM_BUILD

    fun isEnabled(context: Context): Boolean = isAvailable && YtmPreferences(context).enabled

    fun settingsTitle(context: Context): String = context.ytmString("youtube_music", "Online Music")

    @Composable
    fun SettingsEntry(onOpen: () -> Unit) {
        if (!isAvailable) return
        SettingsDivider()
        SettingsNavigationRow(
            title = ytmString("youtube_music", "Online Music"),
            subtitle = ytmString("youtube_music_subtitle", "Account, region, quality, and online playback"),
            icon = Icons.Filled.PlayCircle,
            onClick = onOpen,
        )
    }

    @Composable
    fun SettingsScreen(onEnabledChanged: (Boolean) -> Unit = {}) {
        if (!isAvailable) return
        val context = LocalContext.current
        val preferences = remember(context) { YtmPreferences(context) }
        val accountRepository = remember(context) { YtmAccountRepository(context) }
        var enabled by remember { mutableStateOf(preferences.enabled) }
        var accountName by remember { mutableStateOf(preferences.accountName) }
        var accounts by remember { mutableStateOf(accountRepository.loadAccounts()) }
        var countryContent by remember { mutableStateOf(preferences.countryContent) }
        var quality by remember { mutableStateOf(preferences.quality) }
        var downloadQuality by remember { mutableStateOf(preferences.downloadQuality) }
        var playVideoForVideoTrack by remember { mutableStateOf(preferences.playVideoForVideoTrack) }
        var videoQuality by remember { mutableStateOf(preferences.videoQuality) }
        var downloadVideoQuality by remember { mutableStateOf(preferences.downloadVideoQuality) }
        var sendHistoryFeedback by remember { mutableStateOf(preferences.sendHistoryFeedback) }
        var playAdultContent by remember { mutableStateOf(preferences.playAdultContent) }
        var dialog by remember { mutableStateOf<YtmSettingsDialog?>(null) }

        DisposableEffect(accountRepository, preferences) {
            val observer: (Unit) -> Unit = {
                accounts = accountRepository.loadAccounts()
                val selected = accountRepository.getSelectedAccount()
                preferences.accountName = selected?.name.orEmpty()
                accountName = selected?.name.orEmpty()
            }
            AppEvents.youtubeAccountChanged += observer
            onDispose { AppEvents.youtubeAccountChanged -= observer }
        }

        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 20.dp, top = 92.dp, end = 20.dp, bottom = 116.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            item {
                SettingsSectionTitle(ytmString("youtube_music", "Online Music"))
                SettingsGroup {
                    SettingsSwitchRow(
                        title = ytmString("enable_youtube_music", "Enable online music"),
                        subtitle = ytmString("enable_youtube_music_subtitle", "Show online navigation and search surfaces"),
                        checked = enabled,
                        onCheckedChange = {
                            enabled = it
                            preferences.enabled = it
                            onEnabledChanged(it)
                        },
                    )
                    SettingsDivider()
                    SettingsValueRow(
                        title = ytmString("account", "Account"),
                        subtitle = ytmString("youtube_account_subtitle", "Account used for online music"),
                        value = accountName.ifBlank { ytmString("guest_mode", "Guest mode") },
                        onClick = { dialog = YtmSettingsDialog.Account },
                    )
                    SettingsDivider()
                    SettingsValueRow(
                        title = ytmString("country_content", "Country Content"),
                        subtitle = ytmString("country_content_subtitle", "Region code used for recommendations"),
                        value = countryContent,
                        onClick = { dialog = YtmSettingsDialog.Country },
                    )
                }
            }
            item {
                SettingsSectionTitle(ytmString("quality", "Quality"))
                SettingsGroup {
                    SettingsValueRow(
                        title = ytmString("quality", "Quality"),
                        subtitle = ytmString("quality_subtitle", "Preferred playback quality"),
                        value = quality,
                        onClick = { dialog = YtmSettingsDialog.Quality },
                    )
                    SettingsDivider()
                    SettingsValueRow(
                        title = ytmString("download_quality", "Download Quality"),
                        subtitle = ytmString("download_quality_subtitle", "Preferred audio download quality"),
                        value = downloadQuality,
                        onClick = { dialog = YtmSettingsDialog.DownloadQuality },
                    )
                    SettingsDivider()
                    SettingsSwitchRow(
                        title = ytmString("play_video_for_video_track", "Play video for video track instead audio"),
                        subtitle = ytmString("play_video_for_video_track_subtitle", "Use video playback when an item is a video"),
                        checked = playVideoForVideoTrack,
                        onCheckedChange = {
                            playVideoForVideoTrack = it
                            preferences.playVideoForVideoTrack = it
                        },
                    )
                    SettingsDivider()
                    SettingsValueRow(
                        title = ytmString("video_quality", "Video Quality"),
                        subtitle = ytmString("video_quality_subtitle", "Preferred video playback quality"),
                        value = videoQuality,
                        onClick = { dialog = YtmSettingsDialog.VideoQuality },
                    )
                    SettingsDivider()
                    SettingsValueRow(
                        title = ytmString("download_video_quality", "Download Video Quality"),
                        subtitle = ytmString("download_video_quality_subtitle", "Preferred video download quality"),
                        value = downloadVideoQuality,
                        onClick = { dialog = YtmSettingsDialog.DownloadVideoQuality },
                    )
                }
            }
            item {
                SettingsSectionTitle(ytmString("youtube_music", "Online Music"))
                SettingsGroup {
                    SettingsSwitchRow(
                        title = ytmString("send_history_feedback", "Send history feedback"),
                        subtitle = ytmString("send_history_feedback_subtitle", "Report playback history when signed in"),
                        checked = sendHistoryFeedback,
                        onCheckedChange = {
                            sendHistoryFeedback = it
                            preferences.sendHistoryFeedback = it
                        },
                    )
                    SettingsDivider()
                    SettingsSwitchRow(
                        title = ytmString("play_adult_content", "Play adult content"),
                        subtitle = ytmString("play_adult_content_subtitle", "Allow explicit or age-restricted results"),
                        checked = playAdultContent,
                        onCheckedChange = {
                            playAdultContent = it
                            preferences.playAdultContent = it
                        },
                    )
                }
            }
        }

        when (dialog) {
            YtmSettingsDialog.Account -> {
                LaunchedEffect(dialog) {
                    accounts = accountRepository.loadAccounts()
                    val selected = accountRepository.getSelectedAccount()
                    if (selected != null) {
                        preferences.accountName = selected.name
                        accountName = selected.name
                    }
                }
                AccountDialog(
                    accounts = accounts,
                    onDismiss = { dialog = null },
                    onAddAccount = {
                        dialog = null
                        YtmLoginActivity.start(context)
                    },
                    onSelectAccount = { account ->
                        accountRepository.selectAccount(account.email)
                        accounts = accountRepository.loadAccounts()
                        preferences.accountName = account.name
                        accountName = account.name
                        dialog = null
                    },
                    onRemoveAccount = { account ->
                        accountRepository.removeAccount(account.email)
                        accounts = accountRepository.loadAccounts()
                        val selected = accountRepository.getSelectedAccount()
                        preferences.accountName = selected?.name ?: ""
                        accountName = selected?.name ?: ""
                    },
                    onLogoutAll = {
                        accountRepository.logoutAll()
                        accounts = emptyList()
                        preferences.accountName = ""
                        accountName = ""
                        dialog = null
                    },
                )
            }

            YtmSettingsDialog.Country -> {
                SingleChoiceDialog(
                    title = ytmString("country_content", "Country Content"),
                    options = countryOptions,
                    selectedValue = countryContent,
                    onDismiss = { dialog = null },
                    onSelect = {
                        countryContent = it.value
                        preferences.countryContent = it.value
                        dialog = null
                    },
                )
            }

            YtmSettingsDialog.Quality -> {
                SingleChoiceDialog(
                    title = ytmString("quality", "Quality"),
                    options = qualityOptions,
                    selectedValue = quality,
                    onDismiss = { dialog = null },
                    onSelect = {
                        quality = it.value
                        preferences.quality = it.value
                        dialog = null
                    },
                )
            }

            YtmSettingsDialog.DownloadQuality -> {
                SingleChoiceDialog(
                    title = ytmString("download_quality", "Download Quality"),
                    options = qualityOptions,
                    selectedValue = downloadQuality,
                    onDismiss = { dialog = null },
                    onSelect = {
                        downloadQuality = it.value
                        preferences.downloadQuality = it.value
                        dialog = null
                    },
                )
            }

            YtmSettingsDialog.VideoQuality -> {
                SingleChoiceDialog(
                    title = ytmString("video_quality", "Video Quality"),
                    options = videoQualityOptions,
                    selectedValue = videoQuality,
                    onDismiss = { dialog = null },
                    onSelect = {
                        videoQuality = it.value
                        preferences.videoQuality = it.value
                        dialog = null
                    },
                )
            }

            YtmSettingsDialog.DownloadVideoQuality -> {
                SingleChoiceDialog(
                    title = ytmString("download_video_quality", "Download Video Quality"),
                    options = videoQualityOptions,
                    selectedValue = downloadVideoQuality,
                    onDismiss = { dialog = null },
                    onSelect = {
                        downloadVideoQuality = it.value
                        preferences.downloadVideoQuality = it.value
                        dialog = null
                    },
                )
            }

            null -> {
                Unit
            }
        }
    }

    fun isYtmRoute(route: MainRoute): Boolean = isAvailable && (route == MainRoute.Youtube || route == MainRoute.YoutubeLibrary)

    @Composable
    fun RouteHost(
        route: MainRoute,
        library: LibraryState,
        onSettings: () -> Unit,
        onNavigate: (MainRoute) -> Unit = {},
        onYtmTrackClick: (YtmSong, List<YtmSong>) -> Unit = { _, _ -> },
        onPlaylistClick: (PlaylistGroup) -> Unit = {},
        fancyBackgroundEnabled: Boolean = false,
        modifier: Modifier,
    ) {
        if (!isAvailable) return
        when (route) {
            MainRoute.Youtube -> {
                YoutubeHomeScreen(
                    onSettings = onSettings,
                    onNavigate = onNavigate,
                    onYtmTrackClick = onYtmTrackClick,
                    fancyBackgroundEnabled = fancyBackgroundEnabled,
                    modifier = modifier,
                )
            }

            MainRoute.YoutubeLibrary -> {
                YoutubeLibraryScreen(
                    library = library,
                    onNavigate = onNavigate,
                    onYtmTrackClick = onYtmTrackClick,
                    onPlaylistClick = onPlaylistClick,
                    fancyBackgroundEnabled = fancyBackgroundEnabled,
                    modifier = modifier,
                )
            }

            else -> {
                Unit
            }
        }
    }

    @Composable
    fun BottomNavigation(
        currentRoute: MainRoute,
        onRouteSelected: (MainRoute) -> Unit,
        hazeState: HazeState,
        modifier: Modifier,
    ) {
        if (!isAvailable) return
        val items =
            listOf(
                NavItem(MainRoute.Home, ytmString("my_music", "My Music"), Icons.Filled.LibraryMusic),
                NavItem(MainRoute.Youtube, ytmString("youtube", "Online"), Icons.Filled.MusicNote),
                NavItem(MainRoute.YoutubeLibrary, stringResource(R.string.library), Icons.Filled.Folder),
                NavItem(MainRoute.Search, stringResource(R.string.search), Icons.Filled.Search),
            )
        val density = LocalDensity.current
        val bottomInset =
            with(density) {
                WindowInsets.navigationBars
                    .getBottom(density)
                    .toDp()
            }

        Surface(
            modifier =
                modifier
                    .height(MINI_PLAYER_HEIGHT + bottomInset)
                    .navigationBarsPadding()
                    .hazeEffect(
                        state = hazeState,
                        style = navigationHazeStyle(),
                    ),
            shape =
                RoundedCornerShape(
                    topStart = 28.dp,
                    topEnd = 28.dp,
                ),
            color = Color.Transparent,
        ) {
            Row(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                items.forEach { item ->
                    val selected = currentRoute::class == item.route::class
                    Column(
                        modifier =
                            Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(18.dp))
                                .clickable { onRouteSelected(item.route) },
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Icon(
                            imageVector = item.icon,
                            contentDescription = item.label,
                            tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(22.dp),
                        )
                        Text(
                            text = item.label,
                            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 11.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }

    @Composable
    fun SearchTabs(
        selectedTab: Int,
        onTabSelected: (Int) -> Unit,
    ) {
        if (!isAvailable) return
        Row(
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            PillTab(
                selected = selectedTab == 0,
                text = ytmString("my_music", "My Music"),
                onClick = { onTabSelected(0) },
            )
            PillTab(
                selected = selectedTab == 1,
                text = ytmString("youtube", "Online"),
                onClick = { onTabSelected(1) },
            )
        }
    }

    @Composable
    fun SearchPlaceholder(query: String) {
        if (!isAvailable) return
        SearchEmpty(
            if (query.isBlank()) {
                stringResource(R.string.search_hint)
            } else {
                ytmString("youtube_search_placeholder", "Online search skeleton is ready for API access.")
            },
        )
    }

    @Composable
    fun YtmSearchScreen(
        query: String,
        suggestionInput: String,
        onSuggestionSelected: (String) -> Unit,
        onNavigate: (MainRoute) -> Unit = {},
        onTrackClick: (YtmSong, List<YtmSong>) -> Unit = { _, _ -> },
        modifier: Modifier = Modifier,
    ) {
        if (!isAvailable) return
        val context = LocalContext.current
        val preferences = remember(context) { YtmPreferences(context) }
        var searchResult by remember { mutableStateOf<YtmSearchResult?>(null) }
        var isLoading by remember { mutableStateOf(false) }
        var error by remember { mutableStateOf<String?>(null) }
        var suggestions by remember { mutableStateOf(emptyList<String>()) }
        var showAllSongs by rememberSaveable(query) { mutableStateOf(false) }
        var showAllAlbums by rememberSaveable(query) { mutableStateOf(false) }
        var showAllArtists by rememberSaveable(query) { mutableStateOf(false) }
        var showAllPlaylists by rememberSaveable(query) { mutableStateOf(false) }

        LaunchedEffect(suggestionInput) {
            delay(250)
            suggestions =
                if (suggestionInput.isBlank() || suggestionInput == query) {
                    emptyList()
                } else {
                    YtmRepository(context)
                        .getSearchSuggestions(suggestionInput, preferences.countryContent)
                        .getOrDefault(emptyList())
                }
        }

        LaunchedEffect(query) {
            if (query.isBlank()) {
                searchResult = null
                isLoading = false
                error = null
                return@LaunchedEffect
            }
            isLoading = true
            error = null
            val repo = YtmRepository(context)
            repo
                .search(query, preferences.countryContent)
                .onSuccess { result ->
                    searchResult = result
                    isLoading = false
                }.onFailure { e ->
                    error = "${e.javaClass.simpleName}: ${e.message}"
                    isLoading = false
                }
        }

        LazyColumn(
            modifier = modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 20.dp, top = 12.dp, end = 20.dp, bottom = 116.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            when {
                isLoading -> {
                    item {
                        SearchShimmer()
                    }
                }

                error != null -> {
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            color = MaterialTheme.colorScheme.errorContainer,
                        ) {
                            Column(modifier = Modifier.padding(16.dp)) {
                                Text(
                                    ytmString("search_error", "Search failed"),
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    fontWeight = FontWeight.Bold,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    error ?: "",
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                    }
                }

                searchResult != null -> {
                    val result = searchResult!!

                    if (result.songs.isNotEmpty()) {
                        item { SectionTitle("${ytmString("songs", "Songs")} (${result.songs.size})") }
                        items(if (showAllSongs) result.songs else result.songs.take(4)) { song ->
                            YtmSongRow(
                                song = song,
                                onClick = { onTrackClick(song, result.songs) },
                            )
                        }
                        if (result.songs.size > 4 && !showAllSongs) {
                            item { YtmShowAll { showAllSongs = true } }
                        }
                    }

                    if (result.albums.isNotEmpty()) {
                        item { SectionTitle("${ytmString("albums", "Albums")} (${result.albums.size})") }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(if (showAllAlbums) result.albums else result.albums.take(4)) { album ->
                                    YtmAlbumCard(
                                        album = album,
                                        onClick = { onNavigate(MainRoute.YtmAlbum(album.browseId ?: album.id)) },
                                    )
                                }
                            }
                        }
                        if (result.albums.size > 4 && !showAllAlbums) item { YtmShowAll { showAllAlbums = true } }
                    }

                    if (result.artists.isNotEmpty()) {
                        item { SectionTitle("${ytmString("artists", "Artists")} (${result.artists.size})") }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(if (showAllArtists) result.artists else result.artists.take(4)) { artist ->
                                    YtmArtistCard(
                                        artist = artist,
                                        onClick = { onNavigate(MainRoute.YtmArtist(artist.browseId ?: artist.id)) },
                                    )
                                }
                            }
                        }
                        if (result.artists.size > 4 && !showAllArtists) item { YtmShowAll { showAllArtists = true } }
                    }

                    if (result.playlists.isNotEmpty()) {
                        item { SectionTitle("${ytmString("playlists", "Playlists")} (${result.playlists.size})") }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(if (showAllPlaylists) result.playlists else result.playlists.take(4)) { playlist ->
                                    YtmPlaylistCard(
                                        playlist = playlist,
                                        onClick = { onNavigate(MainRoute.YtmPlaylist(playlist.browseId ?: playlist.id)) },
                                    )
                                }
                            }
                        }
                        if (result.playlists.size > 4 && !showAllPlaylists) item { YtmShowAll { showAllPlaylists = true } }
                    }

                    if (result.songs.isEmpty() && result.albums.isEmpty() && result.artists.isEmpty() && result.playlists.isEmpty()) {
                        item {
                            SearchEmpty(ytmString("no_results", "No results found"))
                        }
                    }
                }
            }

            if (suggestions.isNotEmpty()) {
                item { SectionTitle(ytmString("suggestions", "Suggestions")) }
                items(suggestions) { suggestion ->
                    Row(
                        modifier = Modifier.fillMaxWidth().clickable { onSuggestionSelected(suggestion) }.padding(vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Filled.Search, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(suggestion, modifier = Modifier.padding(start = 14.dp), style = MaterialTheme.typography.bodyLarge)
                    }
                }
            }
        }
    }
}

@Composable
private fun YtmShowAll(onClick: () -> Unit) {
    Text(
        text = stringResource(R.string.show_all),
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 12.dp),
        textAlign = TextAlign.Center,
        color = MaterialTheme.colorScheme.primary,
        fontWeight = FontWeight.Bold,
    )
}

private class YtmPreferences(
    context: Context,
) {
    private val preferences = context.getSharedPreferences("music_preferences", Context.MODE_PRIVATE)

    var enabled: Boolean
        get() = preferences.getBoolean(KEY_ENABLED, BuildConfig.IS_YTM_BUILD)
        set(value) = preferences.edit().putBoolean(KEY_ENABLED, value).apply()

    var accountName: String
        get() = preferences.getString(KEY_ACCOUNT_NAME, "") ?: ""
        set(value) = preferences.edit().putString(KEY_ACCOUNT_NAME, value).apply()

    var countryContent: String
        get() = preferences.getString(KEY_COUNTRY_CONTENT, "US") ?: "US"
        set(value) = preferences.edit().putString(KEY_COUNTRY_CONTENT, value.uppercase()).apply()

    var quality: String
        get() = preferences.getString(KEY_QUALITY, "High") ?: "High"
        set(value) = preferences.edit().putString(KEY_QUALITY, value).apply()

    var downloadQuality: String
        get() = preferences.getString(KEY_DOWNLOAD_QUALITY, "High") ?: "High"
        set(value) = preferences.edit().putString(KEY_DOWNLOAD_QUALITY, value).apply()

    var playVideoForVideoTrack: Boolean
        get() = preferences.getBoolean(KEY_PLAY_VIDEO_FOR_VIDEO_TRACK, false)
        set(value) = preferences.edit().putBoolean(KEY_PLAY_VIDEO_FOR_VIDEO_TRACK, value).apply()

    var videoQuality: String
        get() = preferences.getString(KEY_VIDEO_QUALITY, "720p") ?: "720p"
        set(value) = preferences.edit().putString(KEY_VIDEO_QUALITY, value).apply()

    var downloadVideoQuality: String
        get() = preferences.getString(KEY_DOWNLOAD_VIDEO_QUALITY, "720p") ?: "720p"
        set(value) = preferences.edit().putString(KEY_DOWNLOAD_VIDEO_QUALITY, value).apply()

    var sendHistoryFeedback: Boolean
        get() = preferences.getBoolean(KEY_SEND_HISTORY_FEEDBACK, true)
        set(value) = preferences.edit().putBoolean(KEY_SEND_HISTORY_FEEDBACK, value).apply()

    var playAdultContent: Boolean
        get() = preferences.getBoolean(KEY_PLAY_ADULT_CONTENT, false)
        set(value) = preferences.edit().putBoolean(KEY_PLAY_ADULT_CONTENT, value).apply()

    private companion object {
        const val KEY_ENABLED = "ytm_enabled"
        const val KEY_ACCOUNT_NAME = "ytm_account_name"
        const val KEY_COUNTRY_CONTENT = "ytm_country_content"
        const val KEY_QUALITY = "ytm_quality"
        const val KEY_DOWNLOAD_QUALITY = "ytm_download_quality"
        const val KEY_PLAY_VIDEO_FOR_VIDEO_TRACK = "ytm_play_video_for_video_track"
        const val KEY_VIDEO_QUALITY = "ytm_video_quality"
        const val KEY_DOWNLOAD_VIDEO_QUALITY = "ytm_download_video_quality"
        const val KEY_SEND_HISTORY_FEEDBACK = "ytm_send_history_feedback"
        const val KEY_PLAY_ADULT_CONTENT = "ytm_play_adult_content"
    }
}

private data class OptionItem(
    val value: String,
    val label: String,
)

private val qualityOptions =
    listOf(
        OptionItem(YtmFeature.QUALITY_AUTO, YtmFeature.QUALITY_AUTO),
        OptionItem(YtmFeature.QUALITY_HIGH, YtmFeature.QUALITY_HIGH),
        OptionItem(YtmFeature.QUALITY_MEDIUM, YtmFeature.QUALITY_MEDIUM),
        OptionItem(YtmFeature.QUALITY_LOW, YtmFeature.QUALITY_LOW),
    )

private val videoQualityOptions =
    listOf(
        OptionItem(YtmFeature.QUALITY_AUTO, YtmFeature.QUALITY_AUTO),
        OptionItem(YtmFeature.VIDEO_QUALITY_1080P, YtmFeature.VIDEO_QUALITY_1080P),
        OptionItem(YtmFeature.VIDEO_QUALITY_720P, YtmFeature.VIDEO_QUALITY_720P),
        OptionItem(YtmFeature.VIDEO_QUALITY_480P, YtmFeature.VIDEO_QUALITY_480P),
    )

private val countryOptions =
    listOf<String>(
        "AE",
        "AR",
        "AT",
        "AU",
        "AZ",
        "BA",
        "BD",
        "BE",
        "BG",
        "BH",
        "BO",
        "BR",
        "BY",
        "CA",
        "CH",
        "CL",
        "CO",
        "CR",
        "CY",
        "CZ",
        "DE",
        "DK",
        "DO",
        "DZ",
        "EC",
        "EE",
        "EG",
        "ES",
        "FI",
        "FR",
        "GB",
        "GE",
        "GH",
        "GR",
        "GT",
        "HK",
        "HN",
        "HR",
        "HU",
        "ID",
        "IE",
        "IL",
        "IN",
        "IQ",
        "IS",
        "IT",
        "JM",
        "JO",
        "JP",
        "KE",
        "KH",
        "KR",
        "KW",
        "KZ",
        "LA",
        "LB",
        "LI",
        "LK",
        "LT",
        "LU",
        "LV",
        "LY",
        "MA",
        "ME",
        "MK",
        "MT",
        "MX",
        "MY",
        "NG",
        "NI",
        "NL",
        "NO",
        "NP",
        "NZ",
        "OM",
        "PA",
        "PE",
        "PG",
        "PH",
        "PK",
        "PL",
        "PR",
        "PT",
        "PY",
        "QA",
        "RO",
        "RS",
        "RU",
        "SA",
        "SE",
        "SG",
        "SI",
        "SK",
        "SN",
        "SV",
        "TH",
        "TN",
        "TR",
        "TW",
        "TZ",
        "UA",
        "UG",
        "US",
        "UY",
        "VE",
        "VN",
        "YE",
        "ZA",
        "ZW",
    ).map { code -> OptionItem(code, code) }

private enum class YtmSettingsDialog {
    Account,
    Country,
    Quality,
    DownloadQuality,
    VideoQuality,
    DownloadVideoQuality,
}

private data class NavItem(
    val route: MainRoute,
    val label: String,
    val icon: ImageVector,
)

private data class YtmHomeCacheEntry(
    val result: YtmHomeResult,
    val shelves: List<YtmShelf>,
    val continuation: String?,
)

private object YtmHomeCache {
    private val entries = mutableMapOf<String, YtmHomeCacheEntry>()

    fun get(key: String): YtmHomeCacheEntry? = entries[key]

    fun put(
        key: String,
        entry: YtmHomeCacheEntry,
    ) {
        entries[key] = entry
    }
}

@Composable
private fun navigationHazeStyle(progress: Float = 1f): HazeStyle =
    HazeStyle(
        backgroundColor = MaterialTheme.colorScheme.surface.copy(alpha = progress),
        blurRadius = 24.dp * progress,
        tint = HazeTint(MaterialTheme.colorScheme.surface.copy(alpha = 0.42f * progress)),
    )

@Composable
private fun YoutubeHomeScreen(
    onSettings: () -> Unit,
    onNavigate: (MainRoute) -> Unit = {},
    onYtmTrackClick: (YtmSong, List<YtmSong>) -> Unit = { _, _ -> },
    fancyBackgroundEnabled: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val accountRepository = remember(context) { YtmAccountRepository(context) }
    var selectedAccount by remember { mutableStateOf(accountRepository.getSelectedAccount()) }
    val preferences = remember(context) { YtmPreferences(context) }
    val cacheKey = "${preferences.countryContent}:${selectedAccount?.email.orEmpty()}"
    val cachedHome = remember(cacheKey) { YtmHomeCache.get(cacheKey) }
    var homeResult by remember(cacheKey) { mutableStateOf(cachedHome?.result) }
    var allShelves by remember(cacheKey) { mutableStateOf(cachedHome?.shelves.orEmpty()) }
    var continuation by remember(cacheKey) { mutableStateOf(cachedHome?.continuation) }
    var isLoading by remember(cacheKey) { mutableStateOf(cachedHome == null) }
    var isLoadingMore by remember { mutableStateOf(false) }
    var error by remember(cacheKey) { mutableStateOf<String?>(null) }
    val listState = rememberLazyListState()
    val headerHazeState = rememberHazeState()
    var headerVisible by rememberSaveable { mutableStateOf(true) }
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 96f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "ytm-header-haze",
    )

    DisposableEffect(accountRepository) {
        val observer: (Unit) -> Unit = { selectedAccount = accountRepository.getSelectedAccount() }
        AppEvents.youtubeAccountChanged += observer
        onDispose { AppEvents.youtubeAccountChanged -= observer }
    }

    LaunchedEffect(cacheKey) {
        if (YtmHomeCache.get(cacheKey) != null) return@LaunchedEffect
        isLoading = true
        error = null
        Log.d("YtmHome", "Loading home... country=${preferences.countryContent}")
        val repo = YtmRepository(context)
        repo
            .getHome(preferences.countryContent)
            .onSuccess { result ->
                Log.d("YtmHome", "Home loaded: ${result.shelves.size} shelves, cont=${result.continuation?.take(40)}...")
                homeResult = result
                allShelves = result.shelves
                continuation = result.continuation
                YtmHomeCache.put(cacheKey, YtmHomeCacheEntry(result, result.shelves, result.continuation))
                isLoading = false
            }.onFailure { e ->
                Log.e("YtmHome", "Home load failed: ${e.javaClass.simpleName}: ${e.message}", e)
                error = "${e.javaClass.simpleName}: ${e.message}"
                isLoading = false
            }
    }

    val scope = rememberCoroutineScope()

    val loadMore = {
        val token = continuation
        if (token != null && !isLoadingMore) {
            isLoadingMore = true
            Log.d("YtmHome", "Loading more... token=${token.take(40)}...")
            scope.launch {
                val repo = YtmRepository(context)
                repo
                    .getHomeContinuation(token, preferences.countryContent)
                    .onSuccess { result ->
                        Log.d("YtmHome", "Loaded more: ${result.shelves.size} new shelves, cont=${result.continuation?.take(40)}...")
                        allShelves = allShelves + result.shelves
                        continuation = result.continuation
                        homeResult?.let { cachedResult ->
                            YtmHomeCache.put(
                                cacheKey,
                                YtmHomeCacheEntry(cachedResult, allShelves, result.continuation),
                            )
                        }
                        isLoadingMore = false
                    }.onFailure { e ->
                        Log.e("YtmHome", "Load more failed: ${e.message}")
                        isLoadingMore = false
                    }
            }
        }
        Unit
    }

    val canLoadMore = continuation != null && !isLoadingMore && !isLoading

    LaunchedEffect(listState) {
        var previousIndex = listState.firstVisibleItemIndex
        var previousOffset = listState.firstVisibleItemScrollOffset
        snapshotFlow { listState.firstVisibleItemIndex to listState.firstVisibleItemScrollOffset }
            .collect { (index, offset) ->
                val scrollingDown = index > previousIndex || (index == previousIndex && offset > previousOffset + 8)
                val scrollingUp = index < previousIndex || (index == previousIndex && offset < previousOffset - 8)
                headerVisible =
                    when {
                        index == 0 && offset < 24 -> true
                        scrollingDown -> false
                        scrollingUp -> true
                        else -> headerVisible
                    }
                previousIndex = index
                previousOffset = offset
            }
    }

    LaunchedEffect(listState, continuation, isLoadingMore, isLoading) {
        snapshotFlow {
            val lastVisible =
                listState.layoutInfo.visibleItemsInfo
                    .lastOrNull()
                    ?.index ?: 0
            val totalItems = listState.layoutInfo.totalItemsCount
            lastVisible >= totalItems - 3
        }.collect { shouldLoad ->
            if (shouldLoad && canLoadMore) {
                loadMore()
            }
        }
    }

    Box(
        modifier =
            modifier
                .fillMaxSize()
                .background(if (fancyBackgroundEnabled) Color.Transparent else MaterialTheme.colorScheme.background),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(start = 20.dp, top = 88.dp, end = 20.dp, bottom = 180.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            if (selectedAccount == null) {
                item {
                    YoutubeLoginPromptCard(onClick = onSettings)
                }
            }
            when {
                isLoading -> {
                    item {
                        YouTubeHomeShimmer()
                    }
                }

                error != null -> {
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            color = MaterialTheme.colorScheme.errorContainer,
                        ) {
                            Column(modifier = Modifier.padding(16.dp)) {
                                Text(
                                    ytmString("home_error", "Failed to load home"),
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    fontWeight = FontWeight.Bold,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    error ?: "",
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                                Spacer(Modifier.height(8.dp))
                                Text(
                                    "Check Logcat tag 'YtmRepo' for full request/response details",
                                    color = MaterialTheme.colorScheme.onErrorContainer.copy(alpha = 0.7f),
                                    style = MaterialTheme.typography.labelSmall,
                                )
                            }
                        }
                    }
                }

                homeResult != null -> {
                    val result = homeResult!!
                    if (result.quickPicks.isNotEmpty()) {
                        item { SectionTitle(ytmString("quick_picks", "Quick picks")) }
                        item {
                            QuickPicksShelf(result.quickPicks, onYtmTrackClick)
                        }
                    }

                    allShelves.forEach { shelf ->
                        val shelfSongs = shelf.items.filterIsInstance<YtmItem.Song>().map { it.song }
                        item { SectionTitle(shelf.title) }
                        item {
                            when {
                                shelf.isQuickPicksShelf() && shelfSongs.isNotEmpty() -> {
                                    QuickPicksShelf(shelfSongs, onYtmTrackClick)
                                }

                                shelf.isWideVideoShelf() -> {
                                    YtmWideShelf(
                                        shelf = shelf,
                                        songs = shelfSongs,
                                        onNavigate = onNavigate,
                                        onYtmTrackClick = onYtmTrackClick,
                                    )
                                }

                                else -> {
                                    LazyRow(
                                        contentPadding = PaddingValues(horizontal = 0.dp),
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        items(shelf.items.size) { index ->
                                            when (val item = shelf.items[index]) {
                                                is YtmItem.Song -> {
                                                    YtmSongCard(song = item.song, onClick = { onYtmTrackClick(item.song, shelfSongs) })
                                                }

                                                is YtmItem.Album -> {
                                                    YtmAlbumCard(album = item.album, onClick = {
                                                        onNavigate(
                                                            MainRoute.YtmAlbum(item.album.browseId ?: item.album.id),
                                                        )
                                                    })
                                                }

                                                is YtmItem.Artist -> {
                                                    YtmArtistCard(artist = item.artist, onClick = {
                                                        onNavigate(
                                                            MainRoute.YtmArtist(item.artist.browseId ?: item.artist.id),
                                                        )
                                                    })
                                                }

                                                is YtmItem.Playlist -> {
                                                    YtmPlaylistCard(playlist = item.playlist, onClick = {
                                                        onNavigate(
                                                            MainRoute.YtmPlaylist(item.playlist.browseId ?: item.playlist.id),
                                                        )
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (isLoadingMore) {
                        item {
                            Column(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 16.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(32.dp),
                                    color = MaterialTheme.colorScheme.primary,
                                    strokeWidth = 3.dp,
                                )
                            }
                        }
                    }

                    if (allShelves.isEmpty() && result.quickPicks.isEmpty()) {
                        item {
                            SearchEmpty(
                                ytmString("home_empty", "No content available. Try signing in."),
                                fancyBackgroundEnabled = fancyBackgroundEnabled,
                            )
                        }
                    }
                }
            }
        }

        AnimatedVisibility(
            visible = headerVisible,
            enter = slideInVertically { -it } + fadeIn(),
            exit = slideOutVertically { -it } + fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter),
        ) {
            YoutubeHomeTopBar(
                account = selectedAccount,
                onClick = onSettings,
                hazeState = headerHazeState,
                hazeProgress = headerHazeProgress,
            )
        }
    }
}

@Composable
private fun YoutubeLoginPromptCard(onClick: () -> Unit) {
    Surface(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        shape = RoundedCornerShape(18.dp),
        color = MaterialTheme.colorScheme.primaryContainer,
    ) {
        Row(
            modifier = Modifier.padding(18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                modifier = Modifier.size(44.dp),
                shape = CircleShape,
                color = MaterialTheme.colorScheme.primary,
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        Icons.Default.PlayCircle,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onPrimary,
                    )
                }
            }
            Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
                Text(
                    text = ytmString("login_more_access", "Login to get more access"),
                    color = MaterialTheme.colorScheme.onPrimaryContainer,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    text =
                        ytmString(
                            "login_optional_streaming_limited",
                            "Account is optional, but streaming may not work without login any account. And information is very limited.",
                        ),
                    color = MaterialTheme.colorScheme.onPrimaryContainer.copy(alpha = 0.76f),
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            Icon(
                Icons.Rounded.ChevronRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onPrimaryContainer,
            )
        }
    }
}

@Composable
private fun YoutubeHomeTopBar(
    account: YoutubeMusicAccount?,
    onClick: () -> Unit,
    hazeState: HazeState,
    hazeProgress: Float,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .hazeEffect(state = hazeState, style = navigationHazeStyle(hazeProgress))
                .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = ytmString("youtube", "Online"),
            color = MaterialTheme.colorScheme.primary,
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.weight(1f),
        )
        Surface(
            modifier = Modifier.size(44.dp).clickable(onClick = onClick),
            shape = CircleShape,
            color = MaterialTheme.colorScheme.secondaryContainer,
        ) {
            if (account?.thumbnailUrl != null) {
                AlbumArt(
                    android.net.Uri.parse(account.thumbnailUrl),
                    Modifier.fillMaxSize(),
                    CircleShape,
                )
            } else {
                Box(contentAlignment = Alignment.Center) {
                    Text(
                        text =
                            account
                                ?.name
                                ?.trim()
                                ?.take(1)
                                ?.uppercase()
                                .orEmpty()
                                .ifBlank { "Y" },
                        color = MaterialTheme.colorScheme.onSecondaryContainer,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
        }
    }
}

private fun YtmShelf.isQuickPicksShelf(): Boolean {
    val normalized = title.lowercase()
    return normalized.contains("quick pick") || normalized.contains("pilihan cepat")
}

private fun YtmShelf.isWideVideoShelf(): Boolean {
    val normalized = title.lowercase()
    return normalized.contains("live performance") ||
        normalized.contains("pertunjukan langsung") ||
        normalized.contains("music video") ||
        normalized.contains("video musik")
}

@Composable
private fun QuickPicksShelf(
    songs: List<YtmSong>,
    onYtmTrackClick: (YtmSong, List<YtmSong>) -> Unit,
) {
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val pageWidth = maxWidth * 0.88f
        LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            items(songs.chunked(4)) { page ->
                Column(
                    modifier = Modifier.width(pageWidth),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    page.forEach { song ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable { onYtmTrackClick(song, songs) },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            AlbumArt(
                                song.thumbnailUrl?.let(android.net.Uri::parse),
                                Modifier.size(64.dp),
                                RoundedCornerShape(10.dp),
                            )
                            Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
                                Text(
                                    song.title,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    fontWeight = FontWeight.SemiBold,
                                    style = MaterialTheme.typography.bodyLarge,
                                )
                                Text(
                                    song.artist,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun YtmWideShelf(
    shelf: YtmShelf,
    songs: List<YtmSong>,
    onNavigate: (MainRoute) -> Unit,
    onYtmTrackClick: (YtmSong, List<YtmSong>) -> Unit,
) {
    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val cardWidth = maxWidth * 0.88f
        LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            items(shelf.items) { item ->
                val title: String
                val subtitle: String
                val thumbnailUrl: String?
                val onClick: () -> Unit
                when (item) {
                    is YtmItem.Song -> {
                        title = item.song.title
                        subtitle = item.song.artist
                        thumbnailUrl = item.song.thumbnailUrl
                        onClick = { onYtmTrackClick(item.song, songs) }
                    }

                    is YtmItem.Album -> {
                        title = item.album.title
                        subtitle = item.album.artist
                        thumbnailUrl = item.album.thumbnailUrl
                        onClick = { onNavigate(MainRoute.YtmAlbum(item.album.browseId ?: item.album.id)) }
                    }

                    is YtmItem.Artist -> {
                        title = item.artist.name
                        subtitle = "Artist"
                        thumbnailUrl = item.artist.thumbnailUrl
                        onClick = { onNavigate(MainRoute.YtmArtist(item.artist.browseId ?: item.artist.id)) }
                    }

                    is YtmItem.Playlist -> {
                        title = item.playlist.title
                        subtitle = item.playlist.subtitle
                        thumbnailUrl = item.playlist.thumbnailUrl
                        onClick = { onNavigate(MainRoute.YtmPlaylist(item.playlist.browseId ?: item.playlist.id)) }
                    }
                }
                Column(modifier = Modifier.width(cardWidth).clickable(onClick = onClick)) {
                    AlbumArt(
                        thumbnailUrl?.let(android.net.Uri::parse),
                        Modifier.fillMaxWidth().aspectRatio(16f / 9f),
                        RoundedCornerShape(14.dp),
                    )
                    Text(
                        title,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        fontWeight = FontWeight.SemiBold,
                        style = MaterialTheme.typography.titleMedium,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                    if (subtitle.isNotBlank()) {
                        Text(
                            subtitle,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun YtmSongCard(
    song: YtmSong,
    onClick: () -> Unit,
) {
    YtmHomeCard(song.title, song.artist, song.thumbnailUrl, onClick)
}

@Composable
private fun YtmAlbumCard(
    album: YtmAlbum,
    onClick: () -> Unit,
) {
    YtmHomeCard(album.title, album.artist, album.thumbnailUrl, onClick)
}

@Composable
private fun YtmArtistCard(
    artist: YtmArtist,
    onClick: () -> Unit,
) {
    YtmHomeCard(artist.name, "Artist", artist.thumbnailUrl, onClick)
}

@Composable
private fun YtmPlaylistCard(
    playlist: YtmPlaylist,
    onClick: () -> Unit,
) {
    YtmHomeCard(playlist.title, playlist.subtitle, playlist.thumbnailUrl, onClick)
}

@Composable
private fun YtmPlaylistCardLoading() {
    Column(
        modifier = Modifier.width(128.dp),
    ) {
        Surface(
            modifier = Modifier.fillMaxWidth().aspectRatio(1f),
            shape = RoundedCornerShape(14.dp),
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
        ) {
            Box(contentAlignment = Alignment.Center) {
                CircularProgressIndicator(
                    modifier = Modifier.size(24.dp),
                    color = MaterialTheme.colorScheme.primary,
                    strokeWidth = 2.dp,
                )
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
        Surface(
            modifier = Modifier.height(14.dp).fillMaxWidth(0.8f),
            shape = RoundedCornerShape(4.dp),
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
        ) {}
        Spacer(modifier = Modifier.height(4.dp))
        Surface(
            modifier = Modifier.height(10.dp).fillMaxWidth(0.5f),
            shape = RoundedCornerShape(4.dp),
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
        ) {}
    }
}

@Composable
private fun YtmHomeCard(
    title: String,
    subtitle: String,
    thumbnailUrl: String?,
    onClick: () -> Unit,
) {
    Column(
        modifier = Modifier.width(128.dp).clickable(onClick = onClick),
    ) {
        AlbumArt(
            thumbnailUrl?.let(android.net.Uri::parse),
            Modifier.fillMaxWidth().aspectRatio(1f),
            RoundedCornerShape(14.dp),
        )
        Text(
            title,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(top = 8.dp),
        )
        if (subtitle.isNotBlank()) {
            Text(
                subtitle,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun YtmSongRow(
    song: YtmSong,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AlbumArt(
            song.thumbnailUrl?.let { android.net.Uri.parse(it) },
            Modifier.size(56.dp),
            RoundedCornerShape(8.dp),
        )
        Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
            Text(
                song.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.Medium,
            )
            Text(
                song.artist,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun YtmPlaylistSongRow(
    song: YtmSong,
    showDivider: Boolean,
    onClick: () -> Unit,
) {
    Column {
        Row(
            modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 8.dp, horizontal = 20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AlbumArt(
                song.thumbnailUrl?.let { android.net.Uri.parse(it) },
                Modifier.size(56.dp),
                RoundedCornerShape(8.dp),
            )
            Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
                Text(
                    song.title,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Medium,
                )
                Text(
                    song.artist,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 66.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun YtmAlbumSongRow(
    index: Int,
    queue: List<YtmSong>,
    song: YtmSong,
    showDivider: Boolean,
    onClick: () -> Unit,
) {
    Column {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onClick)
                    .padding(vertical = 8.dp, horizontal = 20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (queue.size > 1) {
                Surface(
                    color = MaterialTheme.colorScheme.surfaceContainer.copy(alpha = 0f),
                ) {
                    Text(
                        text = "${index + 1}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier =
                            Modifier
                                .padding(
                                    start = 0.dp,
                                    top = 10.dp,
                                    end = 20.dp,
                                    bottom = 8.dp,
                                ),
                    )
                }
            }
            AlbumArt(
                song.thumbnailUrl?.let { android.net.Uri.parse(it) },
                Modifier.size(56.dp),
                RoundedCornerShape(8.dp),
            )
            Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
                Text(
                    song.title,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.Medium,
                )
                Text(
                    song.artist,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 66.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f),
            )
        }
    }
}

@Composable
private fun YoutubeLibraryScreen(
    library: LibraryState,
    onNavigate: (MainRoute) -> Unit = {},
    onYtmTrackClick: (YtmSong, List<YtmSong>) -> Unit = { _, _ -> },
    onPlaylistClick: (PlaylistGroup) -> Unit = {},
    fancyBackgroundEnabled: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { YtmPreferences(context) }
    val accountRepository = remember(context) { YtmAccountRepository(context) }
    var libraryResult by remember { mutableStateOf<YtmLibraryResult?>(null) }
    var isLoadingLibrary by remember { mutableStateOf(true) }
    var isLoadingLikedMusic by remember { mutableStateOf(false) }
    var likedMusicDetail by remember { mutableStateOf<YtmPlaylistDetail?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    val hasAccount = remember { accountRepository.getSelectedAccount() != null }
    val listState = rememberLazyListState()
    val headerHazeState = rememberHazeState()
    var headerVisible by rememberSaveable { mutableStateOf(true) }
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 96f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "ytm-library-header-haze",
    )

    // Fetch library
    LaunchedEffect(Unit) {
        if (!hasAccount) {
            isLoadingLibrary = false
            return@LaunchedEffect
        }
        isLoadingLibrary = true
        error = null
        val repo = YtmRepository(context)
        repo
            .getLibrary(preferences.countryContent)
            .onSuccess { result ->
                libraryResult = result
                isLoadingLibrary = false
                // Fetch liked music detail after library loads
                if (result.likedMusic != null) {
                    isLoadingLikedMusic = true
                    repo
                        .getPlaylist(result.likedMusic!!.browseId ?: result.likedMusic!!.id, preferences.countryContent)
                        .onSuccess { detail ->
                            likedMusicDetail = detail
                            isLoadingLikedMusic = false
                        }.onFailure {
                            isLoadingLikedMusic = false
                        }
                }
            }.onFailure { e ->
                error = "${e.javaClass.simpleName}: ${e.message}"
                isLoadingLibrary = false
            }
    }

    LaunchedEffect(listState) {
        var previousIndex = listState.firstVisibleItemIndex
        var previousOffset = listState.firstVisibleItemScrollOffset
        snapshotFlow { listState.firstVisibleItemIndex to listState.firstVisibleItemScrollOffset }
            .collect { (index, offset) ->
                val scrollingDown = index > previousIndex || (index == previousIndex && offset > previousOffset + 8)
                val scrollingUp = index < previousIndex || (index == previousIndex && offset < previousOffset - 8)
                headerVisible =
                    when {
                        index == 0 && offset < 24 -> true
                        scrollingDown -> false
                        scrollingUp -> true
                        else -> headerVisible
                    }
                previousIndex = index
                previousOffset = offset
            }
    }

    Box(
        modifier =
            modifier
                .fillMaxSize()
                .background(if (fancyBackgroundEnabled) Color.Transparent else MaterialTheme.colorScheme.background),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(start = 20.dp, top = 88.dp, end = 20.dp, bottom = 180.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            when {
                !hasAccount -> {
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            color = MaterialTheme.colorScheme.surfaceContainerHigh,
                        ) {
                            Column(modifier = Modifier.padding(18.dp)) {
                                Text(
                                    ytmString("sign_in_required", "Sign in to see your library"),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }

                error != null -> {
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            color = MaterialTheme.colorScheme.errorContainer,
                        ) {
                            Column(modifier = Modifier.padding(16.dp)) {
                                Text(
                                    ytmString("library_error", "Failed to load library"),
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    fontWeight = FontWeight.Bold,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    error ?: "",
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                    }
                }

                else -> {
                    // My Music section (local playlists) - always shown
                    if (library.playlists.isNotEmpty()) {
                        item {
                            SectionTitle(ytmString("my_music", "My Music"))
                        }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(library.playlists.size.coerceAtMost(12)) { index ->
                                    val playlist = library.playlists[index]
                                    YtmPlaylistCard(
                                        playlist =
                                            YtmPlaylist(
                                                id = playlist.id,
                                                title = playlist.title,
                                                thumbnailUrl = playlist.artwork?.toString(),
                                                browseId = playlist.id,
                                            ),
                                        onClick = { onPlaylistClick(playlist) },
                                    )
                                }
                            }
                        }
                    }

                    // Loading indicator while fetching library
                    if (isLoadingLibrary) {
                        item {
                            LibraryShimmer()
                        }
                    }

                    // Liked Music section
                    val result = libraryResult
                    if (result?.likedMusic != null) {
                        item {
                            SectionTitle(ytmString("liked_music", "Liked Music"))
                        }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                if (isLoadingLikedMusic) {
                                    // Loading placeholder for liked music
                                    items(1) {
                                        YtmPlaylistCardLoading()
                                    }
                                } else if (likedMusicDetail != null) {
                                    // Show actual liked music tracks
                                    items(likedMusicDetail!!.songs.take(12).size) { index ->
                                        val song = likedMusicDetail!!.songs[index]
                                        YtmSongCard(
                                            song = song,
                                            onClick = { onYtmTrackClick(song, likedMusicDetail!!.songs) },
                                        )
                                    }
                                } else {
                                    // Show playlist card as fallback
                                    items(1) {
                                        YtmPlaylistCard(
                                            playlist = result.likedMusic!!,
                                            onClick = {
                                                onNavigate(
                                                    MainRoute.YtmPlaylist(result.likedMusic!!.browseId ?: result.likedMusic!!.id),
                                                )
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Playlists section
                    if (result?.playlists?.isNotEmpty() == true) {
                        item {
                            SectionTitle(ytmString("playlists", "Playlists"))
                        }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(result.playlists.size.coerceAtMost(12)) { index ->
                                    val playlist = result.playlists[index]
                                    YtmPlaylistCard(
                                        playlist = playlist,
                                        onClick = { onNavigate(MainRoute.YtmPlaylist(playlist.browseId ?: playlist.id)) },
                                    )
                                }
                            }
                        }
                    }

                    // Recently Added section (max 25 items)
                    if (result?.recentSongs?.isNotEmpty() == true) {
                        item {
                            SectionTitle(ytmString("recently_added", "Recently added"))
                        }
                        item {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                items(result.recentSongs.take(25).size) { index ->
                                    val song = result.recentSongs[index]
                                    YtmSongCard(
                                        song = song,
                                        onClick = { onYtmTrackClick(song, result.recentSongs) },
                                    )
                                }
                            }
                        }
                    }

                    // Empty state
                    if (
                        result == null &&
                        library.playlists.isEmpty()
                    ) {
                        item {
                            SearchEmpty(ytmString("library_empty", "No playlists found"), fancyBackgroundEnabled = fancyBackgroundEnabled)
                        }
                    }
                }
            }
        }

        // Pinned top bar
        AnimatedVisibility(
            visible = headerVisible,
            enter = slideInVertically { -it } + fadeIn(),
            exit = slideOutVertically { -it } + fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter),
        ) {
            LibraryTopBar(
                hazeState = headerHazeState,
                hazeProgress = headerHazeProgress,
            )
        }
    }
}

@Composable
private fun LibraryTopBar(
    hazeState: HazeState,
    hazeProgress: Float,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .hazeEffect(state = hazeState, style = navigationHazeStyle(hazeProgress))
                .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = stringResource(R.string.library),
            color = MaterialTheme.colorScheme.primary,
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
        )
    }
}

@Composable
private fun YtmPlaylistRow(
    playlist: YtmPlaylist,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AlbumArt(
            playlist.thumbnailUrl?.let { android.net.Uri.parse(it) },
            Modifier.size(56.dp),
            RoundedCornerShape(8.dp),
        )
        Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
            Text(
                playlist.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.Medium,
            )
            if (playlist.subtitle.isNotBlank()) {
                Text(
                    playlist.subtitle,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun SettingsSectionTitle(title: String) {
    Text(
        text = title,
        color = MaterialTheme.colorScheme.primary,
        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
        modifier = Modifier.padding(start = 4.dp, bottom = 8.dp),
    )
}

@Composable
private fun SectionTitle(text: String) {
    Row(
        modifier = Modifier.padding(start = 4.dp, top = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = text,
            color = MaterialTheme.colorScheme.onSurface,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold,
        )
        Icon(
            Icons.Rounded.ChevronRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurface,
            modifier = Modifier.size(22.dp),
        )
    }
}

@Composable
private fun SettingsGroup(content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(MaterialTheme.colorScheme.surfaceContainerHigh),
        content = content,
    )
}

@Composable
private fun SettingsNavigationRow(
    title: String,
    subtitle: String,
    icon: ImageVector,
    onClick: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(horizontal = 18.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Surface(modifier = Modifier.size(42.dp), shape = CircleShape, color = MaterialTheme.colorScheme.secondaryContainer) {
            Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onSecondaryContainer, modifier = Modifier.padding(9.dp))
        }
        Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
            Text(
                title,
                color = MaterialTheme.colorScheme.onSurface,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            )
            Spacer(Modifier.height(4.dp))
            Text(subtitle, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun SettingsSwitchRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable { onCheckedChange(!checked) }
                .padding(horizontal = 18.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                title,
                color = MaterialTheme.colorScheme.onSurface,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            )
            Spacer(Modifier.height(4.dp))
            Text(subtitle, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
        }
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

@Composable
private fun SettingsValueRow(
    title: String,
    subtitle: String,
    value: String,
    onClick: (() -> Unit)? = null,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
                .padding(horizontal = 18.dp, vertical = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                title,
                color = MaterialTheme.colorScheme.onSurface,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            )
            Spacer(Modifier.height(4.dp))
            Text(subtitle, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
        }
        Text(
            value,
            color = MaterialTheme.colorScheme.primary,
            style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
        )
    }
}

@Composable
private fun SettingsDivider() {
    HorizontalDivider(
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f),
        modifier = Modifier.padding(horizontal = 18.dp),
    )
}

@Composable
private fun SingleChoiceDialog(
    title: String,
    options: List<OptionItem>,
    selectedValue: String,
    onDismiss: () -> Unit,
    onSelect: (OptionItem) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            LazyColumn(modifier = Modifier.heightIn(max = 420.dp)) {
                items(options, key = { it.value }) { option ->
                    Row(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { onSelect(option) }
                                .padding(horizontal = 12.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            if (option.value == selectedValue) Icons.Rounded.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                            contentDescription = null,
                            tint =
                                if (option.value ==
                                    selectedValue
                                ) {
                                    MaterialTheme.colorScheme.primary
                                } else {
                                    MaterialTheme.colorScheme.onSurfaceVariant
                                },
                            modifier = Modifier.size(24.dp),
                        )
                        Text(
                            option.label,
                            color =
                                if (option.value ==
                                    selectedValue
                                ) {
                                    MaterialTheme.colorScheme.primary
                                } else {
                                    MaterialTheme.colorScheme.onSurface
                                },
                            fontWeight = if (option.value == selectedValue) FontWeight.SemiBold else FontWeight.Normal,
                            modifier = Modifier.weight(1f).padding(start = 14.dp),
                        )
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

@Composable
private fun AccountDialog(
    accounts: List<YoutubeMusicAccount>,
    onDismiss: () -> Unit,
    onAddAccount: () -> Unit,
    onSelectAccount: (YoutubeMusicAccount) -> Unit,
    onRemoveAccount: (YoutubeMusicAccount) -> Unit,
    onLogoutAll: () -> Unit,
) {
    var accountToRemove by remember { mutableStateOf<YoutubeMusicAccount?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(ytmString("account", "Account")) },
        text = {
            Column {
                if (accounts.isEmpty()) {
                    Text(
                        text = ytmString("not_signed_in", "Not signed in"),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(vertical = 8.dp),
                    )
                } else {
                    accounts.forEach { account ->
                        Row(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .combinedClickable(
                                        onClick = { onSelectAccount(account) },
                                        onLongClick = { accountToRemove = account },
                                    ).padding(horizontal = 12.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            if (account.thumbnailUrl != null) {
                                AlbumArt(
                                    android.net.Uri.parse(account.thumbnailUrl),
                                    Modifier.size(40.dp),
                                    CircleShape,
                                )
                            } else {
                                Surface(
                                    modifier = Modifier.size(40.dp),
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.secondaryContainer,
                                ) {
                                    Text(
                                        text = account.name.take(1).uppercase(),
                                        modifier = Modifier.padding(8.dp),
                                        style = MaterialTheme.typography.titleMedium,
                                        color = MaterialTheme.colorScheme.onSecondaryContainer,
                                    )
                                }
                            }
                            Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
                                Text(
                                    account.name,
                                    color = if (account.selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                                    fontWeight = if (account.selected) FontWeight.SemiBold else FontWeight.Normal,
                                )
                                Text(
                                    account.email,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            if (account.selected) {
                                Icon(
                                    Icons.Rounded.CheckCircle,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(22.dp),
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            Row {
                if (accounts.isNotEmpty()) {
                    TextButton(onClick = onLogoutAll) {
                        Text(ytmString("logout_all", "Logout all"))
                    }
                }
                TextButton(onClick = onAddAccount) {
                    Text(ytmString("add_account", "Add account"))
                }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )

    accountToRemove?.let { account ->
        AlertDialog(
            onDismissRequest = { accountToRemove = null },
            title = { Text(ytmString("remove_account", "Remove account")) },
            text = {
                Text(ytmString("remove_account_confirm", "Remove %s? This will sign out from this account.").replace("%s", account.name))
            },
            confirmButton = {
                TextButton(onClick = {
                    onRemoveAccount(account)
                    accountToRemove = null
                }) {
                    Text(stringResource(R.string.ok))
                }
            },
            dismissButton = {
                TextButton(onClick = { accountToRemove = null }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
}

@Composable
private fun SearchEmpty(
    message: String?,
    modifier: Modifier = Modifier,
    fancyBackgroundEnabled: Boolean? = false,
) {
    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.Center,
    ) {
        OutlinedCard(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
            shape = RoundedCornerShape(28.dp),
            colors =
                CardDefaults.outlinedCardColors(
                    containerColor =
                        MaterialTheme.colorScheme.surfaceContainer.copy(
                            alpha = if (fancyBackgroundEnabled == true) FANCY_TAB_CONTENT_ALPHA else 1f,
                        ),
                ),
            border =
                BorderStroke(
                    1.dp,
                    MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.35f),
                ),
        ) {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 28.dp, vertical = 36.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                Surface(
                    shape = CircleShape,
                    color = MaterialTheme.colorScheme.primaryContainer,
                ) {
                    Icon(
                        imageVector = Icons.Default.LibraryMusic,
                        contentDescription = null,
                        modifier = Modifier.padding(18.dp).size(36.dp),
                        tint = MaterialTheme.colorScheme.onPrimaryContainer,
                    )
                }

                Text(
                    text = message ?: "Nothing found",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurface,
                    textAlign = TextAlign.Center,
                )

                Text(
                    text = stringResource(R.string.empty_state_subtitle),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

@Composable
private fun PillTab(
    selected: Boolean,
    text: String,
    onClick: () -> Unit,
) {
    Surface(
        modifier = Modifier.clip(CircleShape).clickable(onClick = onClick),
        shape = CircleShape,
        color = if (selected) MaterialTheme.colorScheme.secondaryContainer else Color.Transparent,
    ) {
        Text(
            text = text,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            style = MaterialTheme.typography.labelLarge,
            color = if (selected) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun PlaylistRow(playlist: PlaylistGroup) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AlbumArt(playlist.artwork, Modifier.size(56.dp), RoundedCornerShape(13.dp))
        Column(modifier = Modifier.weight(1f).padding(start = 14.dp)) {
            Text(playlist.title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 19.sp)
            Text(
                "${playlist.tracks.size} tracks",
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
            )
        }
    }
}

@Composable
private fun ytmString(
    name: String,
    fallback: String,
): String {
    val context = LocalContext.current
    return context.ytmString(name, fallback)
}

@Composable
fun YtmDetailPlaceholder(
    route: MainRoute,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val title =
        when (route) {
            is MainRoute.YtmArtist -> ytmString("artist", "Artist")
            is MainRoute.YtmAlbum -> ytmString("album", "Album")
            is MainRoute.YtmPlaylist -> ytmString("playlist", "Playlist")
            else -> ""
        }

    Column(
        modifier =
            modifier
                .fillMaxSize()
                .background(MaterialTheme.colorScheme.background)
                .padding(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 180.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) {
                Icon(
                    Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            Text(
                text = title,
                color = MaterialTheme.colorScheme.primary,
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
            )
        }
        SearchEmpty(ytmString("detail_placeholder", "Detailed view coming soon."))
    }
}

@Composable
fun YtmAlbumDetailScreen(
    browseId: String,
    onBack: () -> Unit,
    onTrackClick: (YtmSong, List<YtmSong>) -> Unit,
    fancyBackgroundEnabled: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { YtmPreferences(context) }
    val listState = rememberLazyListState()
    var detail by remember(browseId) { mutableStateOf<YtmAlbumDetail?>(null) }
    var error by remember(browseId) { mutableStateOf<String?>(null) }
    val headerHazeState = rememberHazeState()
    val showPinnedTitle by remember {
        derivedStateOf { listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 180 }
    }
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 180f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "ytm-album-header-haze",
    )

    LaunchedEffect(browseId) {
        YtmRepository(context)
            .getAlbum(browseId, preferences.countryContent)
            .onSuccess { detail = it }
            .onFailure { error = it.message ?: it.javaClass.simpleName }
    }

    val background = if (fancyBackgroundEnabled) Color.Transparent else MaterialTheme.colorScheme.background
    val sheetColor =
        MaterialTheme.colorScheme.surfaceContainer.copy(
            alpha = if (fancyBackgroundEnabled) FANCY_TAB_CONTENT_ALPHA else 1f,
        )

    Box(modifier = modifier.fillMaxSize().background(background)) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(top = 72.dp, bottom = 116.dp),
        ) {
            when {
                error != null -> {
                    item { SearchEmpty(error.orEmpty(), fancyBackgroundEnabled = fancyBackgroundEnabled) }
                }

                detail == null -> {
                    item {
                        Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator()
                        }
                    }
                }

                else -> {
                    val album = detail!!
                    val queue = album.songs
                    item {
                        YtmAlbumHeader(
                            album = album,
                            totalDurationMs = queue.sumOf(YtmSong::durationMs),
                        )
                    }
                    if (queue.isEmpty()) {
                        item { SearchEmpty(ytmString("album_empty", "No tracks found"), fancyBackgroundEnabled = fancyBackgroundEnabled) }
                    } else {
                        item {
                            YtmAlbumTrackListHeader(
                                songs = queue,
                                sheetColor = sheetColor,
                                onTrackClick = onTrackClick,
                            )
                        }
                        itemsIndexed(queue, key = { _, song -> song.id }) { index, song ->
                            Surface(modifier = Modifier.fillMaxWidth(), color = sheetColor) {
                                YtmAlbumSongRow(
                                    index = index,
                                    queue = queue,
                                    song = song,
                                    showDivider = index < queue.lastIndex,
                                    onClick = { onTrackClick(song, queue) },
                                )
                            }
                        }
                        item {
                            Surface(
                                modifier = Modifier.fillMaxWidth().height(42.dp),
                                shape = RoundedCornerShape(bottomStart = 28.dp, bottomEnd = 28.dp),
                                color = sheetColor,
                            ) {}
                        }
                    }
                }
            }
        }

        Row(
            modifier =
                Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxWidth()
                    .hazeEffect(state = headerHazeState, style = navigationHazeStyle(headerHazeProgress))
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            Text(
                text = detail?.title.orEmpty(),
                modifier = Modifier.weight(1f),
                color = MaterialTheme.colorScheme.primary.copy(alpha = if (showPinnedTitle) 1f else 0f),
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun YtmAlbumHeader(
    album: YtmAlbumDetail,
    totalDurationMs: Long,
) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 28.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        AlbumArt(
            album.thumbnailUrl?.let(android.net.Uri::parse)
                ?: album.songs
                    .firstOrNull()
                    ?.thumbnailUrl
                    ?.let(android.net.Uri::parse),
            Modifier.size(110.dp),
            RoundedCornerShape(24.dp),
        )
        Text(
            text = album.title,
            modifier = Modifier.padding(top = 24.dp),
            color = MaterialTheme.colorScheme.primary,
            fontSize = 25.sp,
            lineHeight = 33.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (album.artist.isNotBlank()) {
            Text(
                text = album.artist,
                modifier = Modifier.padding(top = 16.dp),
                color = MaterialTheme.colorScheme.primary,
                fontSize = 17.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        val duration = totalDurationMs.toYtmDuration()
        val summary =
            buildList {
                add("${album.songs.size} ${ytmString("songs", "songs")}")
                if (duration.isNotBlank()) add(duration)
                if (album.year.isNotBlank()) add(album.year)
            }.joinToString(" | ")
        Text(
            text = summary,
            modifier = Modifier.padding(top = 8.dp, bottom = 26.dp),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 15.sp,
        )
    }
}

@Composable
private fun YtmAlbumTrackListHeader(
    songs: List<YtmSong>,
    sheetColor: Color,
    onTrackClick: (YtmSong, List<YtmSong>) -> Unit,
) {
    Surface(
        modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        shape = RoundedCornerShape(topStart = 32.dp, topEnd = 32.dp),
        color = sheetColor,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 20.dp, top = 18.dp, end = 20.dp, bottom = 8.dp),
            horizontalArrangement = Arrangement.End,
        ) {
            Surface(shape = CircleShape, color = MaterialTheme.colorScheme.surfaceVariant) {
                IconButton(
                    onClick = {
                        val shuffled = songs.shuffled()
                        shuffled.firstOrNull()?.let { onTrackClick(it, shuffled) }
                    },
                    modifier = Modifier.size(42.dp),
                ) {
                    Icon(Icons.Default.Shuffle, contentDescription = stringResource(R.string.shuffle))
                }
            }
            Surface(
                shape = CircleShape,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(start = 12.dp),
            ) {
                IconButton(
                    onClick = { songs.firstOrNull()?.let { onTrackClick(it, songs) } },
                    modifier = Modifier.size(42.dp),
                ) {
                    Icon(
                        Icons.Default.PlayArrow,
                        contentDescription = stringResource(R.string.play),
                        tint = MaterialTheme.colorScheme.onPrimary,
                    )
                }
            }
        }
    }
}

private fun Long.toYtmDuration(): String {
    if (this <= 0L) return ""
    val totalSeconds = this / 1000L
    val hours = totalSeconds / 3600L
    val minutes = (totalSeconds % 3600L) / 60L
    val seconds = totalSeconds % 60L
    return if (hours > 0L) "%d:%02d:%02d".format(hours, minutes, seconds) else "%d:%02d".format(minutes, seconds)
}

@Composable
fun YtmPlaylistDetailScreen(
    browseId: String,
    onBack: () -> Unit,
    onTrackClick: (YtmSong, List<YtmSong>) -> Unit,
    fancyBackgroundEnabled: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { YtmPreferences(context) }
    val listState = rememberLazyListState()
    var detail by remember(browseId) { mutableStateOf<YtmPlaylistDetail?>(null) }
    var error by remember(browseId) { mutableStateOf<String?>(null) }
    val headerHazeState = rememberHazeState()
    val showPinnedTitle by remember {
        derivedStateOf { listState.firstVisibleItemIndex > 0 || listState.firstVisibleItemScrollOffset > 180 }
    }
    val headerHazeTarget by remember {
        derivedStateOf {
            if (listState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (listState.firstVisibleItemScrollOffset / 180f).coerceIn(0f, 1f)
            }
        }
    }
    val headerHazeProgress by animateFloatAsState(
        targetValue = headerHazeTarget,
        animationSpec = tween(220),
        label = "ytm-playlist-header-haze",
    )

    LaunchedEffect(browseId) {
        YtmRepository(context)
            .getPlaylist(browseId, preferences.countryContent)
            .onSuccess { detail = it }
            .onFailure { error = it.message ?: it.javaClass.simpleName }
    }

    val background = if (fancyBackgroundEnabled) Color.Transparent else MaterialTheme.colorScheme.background
    val sheetColor =
        MaterialTheme.colorScheme.surfaceContainer.copy(alpha = if (fancyBackgroundEnabled) FANCY_TAB_CONTENT_ALPHA else 1f)

    Box(
        modifier = modifier.fillMaxSize().background(background),
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().hazeSource(headerHazeState),
            contentPadding = PaddingValues(top = 72.dp, bottom = 116.dp),
        ) {
            when {
                error != null -> {
                    item { SearchEmpty(error.orEmpty(), fancyBackgroundEnabled = fancyBackgroundEnabled) }
                }

                detail == null -> {
                    item {
                        Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator()
                        }
                    }
                }

                detail!!.songs.isEmpty() -> {
                    item { SearchEmpty(ytmString("playlist_empty", "No tracks found"), fancyBackgroundEnabled = fancyBackgroundEnabled) }
                }

                else -> {
                    val playlist = detail!!
                    val queue = playlist.songs
                    item {
                        Column(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 28.dp, vertical = 8.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            AlbumArt(
                                playlist.thumbnailUrl?.let(android.net.Uri::parse)
                                    ?: queue.firstOrNull()?.thumbnailUrl?.let(android.net.Uri::parse),
                                Modifier.fillMaxWidth(0.34f).aspectRatio(1f),
                                RoundedCornerShape(22.dp),
                            )
                            Text(
                                text = playlist.title,
                                modifier = Modifier.padding(top = 20.dp),
                                color = MaterialTheme.colorScheme.primary,
                                fontSize = 25.sp,
                                fontWeight = FontWeight.Medium,
                                textAlign = TextAlign.Center,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (playlist.subtitle.isNotBlank()) {
                                Text(
                                    playlist.subtitle,
                                    modifier = Modifier.padding(top = 6.dp),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    textAlign = TextAlign.Center,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                "${queue.size} ${ytmString("songs", "songs")}",
                                modifier = Modifier.padding(top = 8.dp, bottom = 22.dp),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                            color = sheetColor.copy(alpha = if (fancyBackgroundEnabled) FANCY_TAB_CONTENT_ALPHA else 1f),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth().padding(12.dp),
                                horizontalArrangement = Arrangement.End,
                            ) {
                                Surface(
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.padding(start = 12.dp),
                                ) {
                                    IconButton(
                                        onClick = { onTrackClick(queue.first(), queue) },
                                        modifier = Modifier.size(42.dp),
                                    ) {
                                        Icon(
                                            Icons.Default.PlayArrow,
                                            contentDescription = stringResource(R.string.play),
                                            tint = MaterialTheme.colorScheme.onPrimary,
                                        )
                                    }
                                }
                            }
                        }
                    }
                    itemsIndexed(queue, key = { _, it -> it.id }) { index, song ->
                        Surface(
                            modifier = Modifier.fillMaxWidth(),
                            color = sheetColor.copy(alpha = if (fancyBackgroundEnabled) FANCY_TAB_CONTENT_ALPHA else 1f),
                        ) {
                            YtmPlaylistSongRow(
                                song = song,
                                showDivider = index < queue.lastIndex,
                                onClick = { onTrackClick(song, queue) },
                            )
                        }
                    }
                    item {
                        Surface(
                            modifier = Modifier.fillMaxWidth().height(42.dp),
                            shape = RoundedCornerShape(bottomStart = 28.dp, bottomEnd = 28.dp),
                            color = sheetColor.copy(alpha = if (fancyBackgroundEnabled) FANCY_TAB_CONTENT_ALPHA else 1f),
                        ) {}
                    }
                }
            }
        }

        Row(
            modifier =
                Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxWidth()
                    .hazeEffect(state = headerHazeState, style = navigationHazeStyle(headerHazeProgress))
                    .padding(start = 8.dp, top = 18.dp, end = 8.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
            Text(
                text = detail?.title.orEmpty(),
                modifier = Modifier.weight(1f),
                color = MaterialTheme.colorScheme.primary.copy(alpha = if (showPinnedTitle) 1f else 0f),
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

private fun Context.ytmString(
    name: String,
    fallback: String,
): String {
    val id = resources.getIdentifier(name, "string", packageName)
    return if (id != 0) getString(id) else fallback
}

// Shimmer/Skeleton loading effect
@Composable
private fun rememberShimmerBrush(): Brush {
    val shimmerColors =
        listOf(
            MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.6f),
            MaterialTheme.colorScheme.surfaceContainer.copy(alpha = 0.2f),
            MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.6f),
        )
    val transition = rememberInfiniteTransition(label = "shimmer")
    val translateAnim by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1000f,
        animationSpec =
            infiniteRepeatable(
                animation = tween(1200, easing = LinearEasing),
            ),
        label = "shimmer-translate",
    )
    return Brush.linearGradient(
        colors = shimmerColors,
        start = Offset(translateAnim - 200f, translateAnim - 200f),
        end = Offset(translateAnim, translateAnim),
    )
}

@Composable
private fun ShimmerBox(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 8.dp,
) {
    val brush = rememberShimmerBrush()
    Box(
        modifier =
            modifier
                .clip(RoundedCornerShape(cornerRadius))
                .background(brush),
    )
}

@Composable
private fun ShimmerCard(modifier: Modifier = Modifier) {
    Column(modifier = modifier.width(150.dp)) {
        ShimmerBox(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(1f),
            cornerRadius = 14.dp,
        )
        Spacer(modifier = Modifier.height(8.dp))
        ShimmerBox(
            modifier =
                Modifier
                    .height(14.dp)
                    .fillMaxWidth(0.8f),
        )
        Spacer(modifier = Modifier.height(4.dp))
        ShimmerBox(
            modifier =
                Modifier
                    .height(10.dp)
                    .fillMaxWidth(0.5f),
        )
    }
}

@Composable
private fun ShimmerRow(count: Int = 5) {
    LazyRow(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        items(count) {
            ShimmerCard()
        }
    }
}

@Composable
private fun YouTubeHomeShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        ShimmerBox(
            modifier =
                Modifier
                    .height(28.dp)
                    .fillMaxWidth(0.4f),
        )
        ShimmerRow(count = 5)
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.3f),
        )
        ShimmerRow(count = 5)
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.25f),
        )
        ShimmerRow(count = 5)
    }
}

@Composable
private fun LibraryShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.3f),
        )
        ShimmerRow(count = 4)
        ShimmerBox(
            modifier =
                Modifier
                    .height(20.dp)
                    .fillMaxWidth(0.25f),
        )
        ShimmerRow(count = 4)
    }
}

@Composable
private fun SearchShimmer() {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        repeat(6) {
            Row(modifier = Modifier.fillMaxWidth()) {
                ShimmerBox(
                    modifier = Modifier.size(56.dp),
                    cornerRadius = 8.dp,
                )
                Column(
                    modifier =
                        Modifier
                            .weight(1f)
                            .padding(start = 12.dp),
                    verticalArrangement = Arrangement.Center,
                ) {
                    ShimmerBox(
                        modifier =
                            Modifier
                                .height(14.dp)
                                .fillMaxWidth(0.7f),
                    )
                    Spacer(modifier = Modifier.height(6.dp))
                    ShimmerBox(
                        modifier =
                            Modifier
                                .height(12.dp)
                                .fillMaxWidth(0.5f),
                    )
                }
            }
        }
    }
}
