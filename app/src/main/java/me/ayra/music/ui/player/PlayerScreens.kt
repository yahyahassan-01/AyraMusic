package me.ayra.music.ui.player

import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.AnchoredDraggableDefaults
import androidx.compose.foundation.gestures.AnchoredDraggableState
import androidx.compose.foundation.gestures.DraggableAnchors
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.anchoredDraggable
import androidx.compose.foundation.gestures.animateTo
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.DragIndicator
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.ManageSearch
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.QueueMusic
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material.icons.filled.Sort
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ElevatedCard
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import java.util.Locale
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import androidx.palette.graphics.Palette
import coil3.ImageLoader
import coil3.compose.AsyncImage
import coil3.compose.SubcomposeAsyncImage
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.toBitmap
import com.google.android.material.color.utilities.TonalPalette
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import me.ayra.music.AudioInfo
import me.ayra.music.BuildConfig
import me.ayra.music.PlayerState
import me.ayra.music.R
import me.ayra.music.Track
import me.ayra.music.lyrics.LrclibLyricsProvider
import me.ayra.music.lyrics.LyricsRenderer
import me.ayra.music.lyrics.LyricsRepository
import me.ayra.music.lyrics.LyricsSearchResult
import me.ayra.music.ui.components.BouncyDropdownMenu
import me.ayra.music.ui.components.BouncyDropdownMenuItem
import me.ayra.music.util.AppEvents
import me.ayra.music.util.MusicPreferences
import me.ayra.music.ytm.AudioMetadata
import me.ayra.music.ytm.YtmDownloadProgress
import me.ayra.music.ytm.YtmDownloadService
import me.ayra.music.ytm.YtmFeature
import me.ayra.music.ytm.ytmVideoId
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState
import java.util.Collections
import java.util.LinkedHashMap
import kotlin.math.roundToInt
import kotlin.math.roundToLong

data class PlayerSheetState(
    val progress: Float,
)

private enum class PlayerSheetAnchor {
    Expanded,
    Collapsed,
}

private enum class PlayerUpperContent {
    Cover,
    Lyrics,
    Playlist,
}

private enum class PlayerQueueSort {
    Custom,
    DateAdded,
    Name,
    Artist,
}

private data class MiniPlayerAccent(
    val primary: Color,
    val container: Color,
    val onContainer: Color,
    val fullscreen: Color,
    val onFullscreen: Color,
)

/**
 * Animation-related state for the player sheet.
 * Separated from UI state to reduce recomposition scope.
 */
@Stable
private class PlayerAnimationState {
    var upperContent by mutableStateOf(PlayerUpperContent.Cover)
    var expandedCoverTopPx by mutableFloatStateOf(0f)
    var expandedCoverStartPx by mutableFloatStateOf(0f)
    var expandedCoverSizePx by mutableFloatStateOf(0f)
    var coverAnchorReady by mutableStateOf(false)
}

/**
 * UI state for the player surface.
 * Separated from animation state to reduce recomposition scope.
 */
@Stable
private class PlayerUiState {
    var disableAlbumDynamicColor by mutableStateOf(false)
    var fancyPlayerEnabled by mutableStateOf(false)
    var showAudioInfo by mutableStateOf(true)
    var artworkSeedColor by mutableStateOf<Int?>(null)
    var surfaceRootCoordinates by mutableStateOf<LayoutCoordinates?>(null)
}

private data class ChannelOutputOption(
    val value: String,
    val labelRes: Int,
)

private val playerChannelOutputOptions =
    listOf(
        ChannelOutputOption("Auto", R.string.channel_output_auto),
        ChannelOutputOption("AllChannels", R.string.channel_output_all),
        ChannelOutputOption("Channel1", R.string.channel_output_1),
        ChannelOutputOption("Channel2", R.string.channel_output_2),
        ChannelOutputOption("Channel3", R.string.channel_output_3),
        ChannelOutputOption("Channel4", R.string.channel_output_4),
        ChannelOutputOption("Stereo12", R.string.channel_output_stereo12),
        ChannelOutputOption("Stereo34", R.string.channel_output_stereo34),
    )

private val artworkSeedColorCache =
    Collections.synchronizedMap(
        object : LinkedHashMap<String, Int?>(40, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Int?>): Boolean = size > 40
        },
    )

@Composable
fun AlbumArt(
    artwork: Uri?,
    modifier: Modifier,
    shape: RoundedCornerShape,
    contentScale: ContentScale = ContentScale.Crop,
    highQuality: Boolean = false,
) {
    val context = LocalContext.current
    val model =
        remember(artwork, highQuality) {
            if (artwork != null && highQuality) {
                ImageRequest
                    .Builder(context)
                    .data(artwork)
                    .size(1200)
                    .memoryCacheKey("$artwork:player-cover-hq")
                    .build()
            } else {
                artwork
            }
        }
    Box(
        modifier =
            modifier
                .clip(shape)
                .background(MaterialTheme.colorScheme.surfaceVariant),
        contentAlignment = Alignment.Center,
    ) {
        if (artwork != null) {
            SubcomposeAsyncImage(
                model = model,
                contentDescription = null,
                contentScale = contentScale,
                filterQuality = FilterQuality.High,
                modifier = Modifier.fillMaxSize(),
                loading = {
                    Icon(
                        Icons.Default.MusicNote,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier =
                            Modifier
                                .size(30.dp)
                                .padding(12.dp),
                    )
                },
                error = {
                    Icon(
                        Icons.Default.MusicNote,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier =
                            Modifier
                                .size(30.dp)
                                .padding(12.dp),
                    )
                },
            )
        } else {
            Icon(
                Icons.Default.MusicNote,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(30.dp),
            )
        }
    }
}

@OptIn(ExperimentalAnimationApi::class)
@Composable
fun PlayerSheet(
    playerState: PlayerState,
    isFavorite: Boolean,
    expandRequest: Int,
    playlistExpandRequest: Int,
    onExpandRequestConsumed: () -> Unit = {},
    onPlaylistExpandRequestConsumed: () -> Unit = {},
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onPlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    collapsedBottomPadding: Dp = 0.dp,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    var miniPlayerStyle by remember { mutableStateOf(preferences.loadMiniPlayerStyle()) }
    DisposableEffect(preferences) {
        val listener =
            android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
                miniPlayerStyle = preferences.loadMiniPlayerStyle()
            }
        preferences.registerSettingsListener(listener)
        onDispose { preferences.unregisterSettingsListener(listener) }
    }
    val density = LocalDensity.current
    val coroutineScope = rememberCoroutineScope()
    val miniPlayerHeight = 68.dp
    val animState = remember { PlayerAnimationState() }
    val draggableState =
        remember {
            AnchoredDraggableState<PlayerSheetAnchor>(
                initialValue = PlayerSheetAnchor.Collapsed,
            )
        }

    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        val floatingMiniPlayer = miniPlayerStyle != MusicPreferences.MINI_PLAYER_STYLE_FILLED
        val collapsedOffsetPx =
            with(density) {
                (maxHeight - miniPlayerHeight - collapsedBottomPadding).toPx().coerceAtLeast(0f)
            }
        val miniHorizontalPadding = if (floatingMiniPlayer) 10.dp else 0.dp
        val maxCoverSize = (maxWidth - 48.dp).coerceAtMost(maxHeight * 0.35f)

        // Update anchors whenever the collapsed offset changes (e.g., after initial layout).
        // Using LaunchedEffect ensures the anchors are set before any animation starts.
        LaunchedEffect(collapsedOffsetPx) {
            draggableState.updateAnchors(
                DraggableAnchors {
                    PlayerSheetAnchor.Expanded at 0f
                    PlayerSheetAnchor.Collapsed at collapsedOffsetPx
                },
            )
        }

        LaunchedEffect(expandRequest, collapsedOffsetPx) {
            if (expandRequest > 0) {
                animState.upperContent = PlayerUpperContent.Cover
                draggableState.animateTo(PlayerSheetAnchor.Expanded)
                onExpandRequestConsumed()
            }
        }

        LaunchedEffect(playlistExpandRequest, collapsedOffsetPx) {
            if (playlistExpandRequest > 0) {
                animState.upperContent = PlayerUpperContent.Playlist
                draggableState.animateTo(PlayerSheetAnchor.Expanded)
                onPlaylistExpandRequestConsumed()
            }
        }

        PredictiveBackHandler(enabled = draggableState.currentValue == PlayerSheetAnchor.Expanded) { backProgress ->
            if (animState.upperContent != PlayerUpperContent.Cover) {
                backProgress.collect { }
                animState.upperContent = PlayerUpperContent.Cover
            } else {
                try {
                    backProgress.collect { event ->
                        val targetOffset = collapsedOffsetPx * event.progress.coerceIn(0f, 1f)
                        val currentOffset = draggableState.offset.takeIf { !it.isNaN() } ?: 0f
                        draggableState.dispatchRawDelta(targetOffset - currentOffset)
                    }
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                } catch (_: CancellationException) {
                    draggableState.animateTo(PlayerSheetAnchor.Expanded)
                }
            }
        }

        val offsetPx = draggableState.offset.takeIf { !it.isNaN() } ?: collapsedOffsetPx
        val progress = (1f - (offsetPx / collapsedOffsetPx.coerceAtLeast(1f))).coerceIn(0f, 1f)
        val sheetState = PlayerSheetState(progress)
        val topCornerRadius = lerp(24.dp, 12.dp, progress)
        val bottomCollapsedRadius = if (floatingMiniPlayer) 24.dp else 0.dp
        val bottomCornerRadius = lerp(bottomCollapsedRadius, 12.dp, progress)
        val horizontalPadding = lerp(miniHorizontalPadding, 0.dp, progress)
        val sheetHeight = lerp(miniPlayerHeight, maxHeight, progress)

        PlayerSurface(
            sheetState = sheetState,
            playerState = playerState,
            isFavorite = isFavorite,
            animState = animState,
            miniPlayerHeight = miniPlayerHeight,
            maxCoverSize = maxCoverSize,
            onExpand = { coroutineScope.launch { draggableState.animateTo(PlayerSheetAnchor.Expanded) } },
            onMinimize = {
                if (animState.upperContent != PlayerUpperContent.Cover) {
                    animState.upperContent = PlayerUpperContent.Cover
                } else {
                    coroutineScope.launch { draggableState.animateTo(PlayerSheetAnchor.Collapsed) }
                }
            },
            onExpandPlaylist = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Playlist
                    draggableState.animateTo(PlayerSheetAnchor.Expanded)
                }
            },
            onSettings = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onSettings()
                }
            },
            onAddTo = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAddTo(track)
                }
            },
            onDeleteTrack = onDeleteTrack,
            onShareTrack = onShareTrack,
            onAlbum = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAlbum(track)
                }
            },
            onArtist = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onArtist(track)
                }
            },
            onChannelOutput = { track ->
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onChannelOutput(track)
                }
            },
            onAddTracksToCurrentQueueRoute = {
                coroutineScope.launch {
                    animState.upperContent = PlayerUpperContent.Cover
                    draggableState.animateTo(PlayerSheetAnchor.Collapsed)
                    onAddTracksToCurrentQueueRoute()
                }
            },
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onToggleFavorite = onToggleFavorite,
            onLyrics = { animState.upperContent = PlayerUpperContent.Lyrics },
            onExitUpperContent = { animState.upperContent = PlayerUpperContent.Cover },
            onSeek = onSeek,
            onShuffle = onShuffle,
            onQueueTrackClick = onQueueTrackClick,
            onPrevious = onPrevious,
            onPlayPause = onPlayPause,
            onNext = onNext,
            onRepeat = onRepeat,
            onSetSleepTimer = onSetSleepTimer,
            onCancelSleepTimer = onCancelSleepTimer,
            modifier =
                Modifier
                    .fillMaxWidth()
                    .height(sheetHeight)
                    .padding(horizontal = horizontalPadding)
                    .offsetY(offsetPx)
                    .anchoredDraggable(
                        state = draggableState,
                        orientation = Orientation.Vertical,
                        enabled = animState.upperContent == PlayerUpperContent.Cover,
                        flingBehavior =
                            AnchoredDraggableDefaults.flingBehavior(
                                state = draggableState,
                                positionalThreshold = { distance -> distance * 0.45f },
                                animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                            ),
                    ),
            shape =
                RoundedCornerShape(
                    topStart = topCornerRadius,
                    topEnd = topCornerRadius,
                    bottomStart = bottomCornerRadius,
                    bottomEnd = bottomCornerRadius,
                ),
        )
    }
}

private fun Modifier.offsetY(offsetPx: Float): Modifier =
    this.then(
        Modifier
            .padding(top = 0.dp)
            .then(
                Modifier.offset { IntOffset(0, offsetPx.roundToInt()) },
            ),
    )

@OptIn(ExperimentalAnimationApi::class)
@Composable
private fun PlayerSurface(
    sheetState: PlayerSheetState,
    playerState: PlayerState,
    isFavorite: Boolean,
    animState: PlayerAnimationState,
    miniPlayerHeight: Dp,
    maxCoverSize: Dp,
    onExpand: () -> Unit,
    onMinimize: () -> Unit,
    onExpandPlaylist: () -> Unit,
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onLyrics: () -> Unit,
    onExitUpperContent: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    modifier: Modifier,
    shape: RoundedCornerShape,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    val uiState = remember { PlayerUiState() }
    LaunchedEffect(Unit) {
        uiState.disableAlbumDynamicColor = preferences.loadDisableAlbumDynamicColor()
        uiState.fancyPlayerEnabled = preferences.loadFancyPlayerEnabled()
        uiState.showAudioInfo = preferences.loadShowAudioInfo()
    }
    DisposableEffect(preferences) {
        val listener =
            SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
                uiState.disableAlbumDynamicColor = preferences.loadDisableAlbumDynamicColor()
                uiState.fancyPlayerEnabled = preferences.loadFancyPlayerEnabled()
                uiState.showAudioInfo = preferences.loadShowAudioInfo()
            }
        preferences.registerSettingsListener(listener)
        onDispose { preferences.unregisterSettingsListener(listener) }
    }
    val darkTheme = isSystemInDarkTheme()
    val progress = sheetState.progress
    val collapsedVisible = 1f - progress
    val expandedVisible = progress
    val collapsedInteractive = collapsedVisible >= 0.5f
    val expandedInteractive = expandedVisible >= 0.5f
    val track = playerState.currentTrack
    val artwork = track?.albumArtUri
    val defaultMiniAccent =
        MiniPlayerAccent(
            primary = MaterialTheme.colorScheme.primary,
            container = MaterialTheme.colorScheme.primaryContainer,
            onContainer = MaterialTheme.colorScheme.onPrimaryContainer,
            fullscreen = MaterialTheme.colorScheme.background,
            onFullscreen = MaterialTheme.colorScheme.onSurface,
        )
    val miniAccent =
        uiState.artworkSeedColor?.takeUnless { uiState.disableAlbumDynamicColor }?.let { seed ->
            miniPlayerAccentFromSeed(seed, darkTheme)
        } ?: defaultMiniAccent
    val animatedMiniContainer by animateColorAsState(
        targetValue = miniAccent.container,
        animationSpec = tween(durationMillis = 450),
        label = "mini-container-accent",
    )
    val animatedMiniOnContainer by animateColorAsState(
        targetValue = miniAccent.onContainer,
        animationSpec = tween(durationMillis = 450),
        label = "mini-on-container-accent",
    )
    val animatedPrimary by animateColorAsState(
        targetValue = miniAccent.primary,
        animationSpec = tween(durationMillis = 450),
        label = "player-primary-accent",
    )
    val animatedFullscreen by animateColorAsState(
        targetValue = miniAccent.fullscreen,
        animationSpec = tween(durationMillis = 450),
        label = "fullscreen-accent",
    )
    val animatedOnFullscreen by animateColorAsState(
        targetValue = miniAccent.onFullscreen,
        animationSpec = tween(durationMillis = 450),
        label = "fullscreen-on-accent",
    )
    val surfaceColor =
        lerp(
            animatedMiniContainer,
            animatedFullscreen,
            progress,
        )
    val contentColor =
        lerp(
            animatedMiniOnContainer,
            animatedOnFullscreen,
            progress,
        )
    val animatedMiniAccent =
        miniAccent.copy(
            primary = animatedPrimary,
            container = animatedMiniContainer,
            onContainer = animatedMiniOnContainer,
            fullscreen = animatedFullscreen,
            onFullscreen = animatedOnFullscreen,
        )

    LaunchedEffect(track?.id, artwork, track?.uri, uiState.disableAlbumDynamicColor) {
        uiState.artworkSeedColor =
            if (uiState.disableAlbumDynamicColor) {
                null
            } else {
                track?.let { loadTrackSeedColor(context, it.albumArtUri, it.uri) }
            }
    }

    val density = LocalDensity.current
    val onCoverSlotChanged: (LayoutCoordinates) -> Unit = { coverCoordinates ->
        uiState.surfaceRootCoordinates?.let { root ->
            val relativePosition = root.localPositionOf(coverCoordinates, Offset.Zero)
            animState.expandedCoverTopPx = relativePosition.y
            animState.expandedCoverStartPx = relativePosition.x
            animState.expandedCoverSizePx = coverCoordinates.size.width.toFloat()
            animState.coverAnchorReady = true
        }
    }
    val hasMeasuredCoverSlot = animState.expandedCoverSizePx > 0f
    val expandedCoverTop = with(density) { animState.expandedCoverTopPx.toDp() }
    val expandedCoverStart = with(density) { animState.expandedCoverStartPx.toDp() }
    val expandedCoverSize =
        if (hasMeasuredCoverSlot) with(density) { animState.expandedCoverSizePx.toDp() } else maxCoverSize

    Surface(
        modifier = modifier,
        shape = shape,
        color = surfaceColor,
        contentColor = contentColor,
        tonalElevation = 4.dp,
    ) {
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .onGloballyPositioned { uiState.surfaceRootCoordinates = it },
        ) {
            if (uiState.fancyPlayerEnabled && artwork != null) {
                FancyPlayerBackground(
                    artwork = artwork,
                    tint = animatedFullscreen,
                    alpha = progress,
                    modifier = Modifier.fillMaxSize(),
                )
            }

            if (progress < 0.5f) {
                ExpandedPlayerContent(
                    maxCoverSize = maxCoverSize,
                    playerState = playerState,
                    isFavorite = isFavorite,
                    upperContent = animState.upperContent,
                    alpha = expandedVisible,
                    enabled = expandedInteractive,
                    progress = progress,
                    onMinimize = onMinimize,
                    onSettings = onSettings,
                    onAddTo = onAddTo,
                    onDeleteTrack = onDeleteTrack,
                    onShareTrack = onShareTrack,
                    onAlbum = onAlbum,
                    onArtist = onArtist,
                    onChannelOutput = onChannelOutput,
                    onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                    onReplaceCurrentQueue = onReplaceCurrentQueue,
                    onToggleFavorite = onToggleFavorite,
                    onLyrics = onLyrics,
                    onPlaylist = onExpandPlaylist,
                    onExitUpperContent = onExitUpperContent,
                    onSeek = onSeek,
                    onShuffle = onShuffle,
                    onQueueTrackClick = onQueueTrackClick,
                    onPrevious = onPrevious,
                    onPlayPause = onPlayPause,
                    onNext = onNext,
                    onRepeat = onRepeat,
                    onSetSleepTimer = onSetSleepTimer,
                    onCancelSleepTimer = onCancelSleepTimer,
                    seekAccent = animatedMiniAccent.primary,
                    onCoverSlotChanged = onCoverSlotChanged,
                    modifier = Modifier.fillMaxSize(),
                )
                CollapsedPlayerContent(
                    playerState = playerState,
                    alpha = collapsedVisible,
                    enabled = collapsedInteractive,
                    accent = animatedMiniAccent,
                    miniPlayerHeight = miniPlayerHeight,
                    onExpand = onExpand,
                    onPlayPause = onPlayPause,
                    onPrevious = onPrevious,
                    onNext = onNext,
                    onPlaylist = onExpandPlaylist,
                    modifier = Modifier.align(Alignment.TopCenter),
                )
            } else {
                CollapsedPlayerContent(
                    playerState = playerState,
                    alpha = collapsedVisible,
                    enabled = collapsedInteractive,
                    accent = animatedMiniAccent,
                    miniPlayerHeight = miniPlayerHeight,
                    onExpand = onExpand,
                    onPlayPause = onPlayPause,
                    onPrevious = onPrevious,
                    onNext = onNext,
                    onPlaylist = onExpandPlaylist,
                    modifier = Modifier.align(Alignment.TopCenter),
                )
                ExpandedPlayerContent(
                    maxCoverSize = maxCoverSize,
                    playerState = playerState,
                    isFavorite = isFavorite,
                    upperContent = animState.upperContent,
                    alpha = expandedVisible,
                    enabled = expandedInteractive,
                    progress = progress,
                    onMinimize = onMinimize,
                    onSettings = onSettings,
                    onAddTo = onAddTo,
                    onDeleteTrack = onDeleteTrack,
                    onShareTrack = onShareTrack,
                    onAlbum = onAlbum,
                    onArtist = onArtist,
                    onChannelOutput = onChannelOutput,
                    onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                    onReplaceCurrentQueue = onReplaceCurrentQueue,
                    onToggleFavorite = onToggleFavorite,
                    onLyrics = onLyrics,
                    onPlaylist = onExpandPlaylist,
                    onExitUpperContent = onExitUpperContent,
                    onSeek = onSeek,
                    onShuffle = onShuffle,
                    onQueueTrackClick = onQueueTrackClick,
                    onPrevious = onPrevious,
                    onPlayPause = onPlayPause,
                    onNext = onNext,
                    onRepeat = onRepeat,
                    onSetSleepTimer = onSetSleepTimer,
                    onCancelSleepTimer = onCancelSleepTimer,
                    seekAccent = animatedMiniAccent.primary,
                    onCoverSlotChanged = onCoverSlotChanged,
                    modifier = Modifier.fillMaxSize(),
                )
            }

            AnchoredCoverArt(
                artwork = playerState.currentTrack?.albumArtUri,
                progress = progress,
                coverAnchorReady = animState.coverAnchorReady,
                visible = animState.upperContent == PlayerUpperContent.Cover,
                miniPlayerHeight = miniPlayerHeight,
                expandedTop = expandedCoverTop,
                expandedStart = expandedCoverStart,
                expandedSize = expandedCoverSize,
                onExpand = onExpand,
                onLyrics = onLyrics,
                modifier = Modifier.align(Alignment.TopStart),
            )
        }
    }
}

@Composable
private fun FancyPlayerBackground(
    artwork: Uri,
    tint: Color,
    alpha: Float,
    modifier: Modifier = Modifier,
) {
    val visibleAlpha = alpha.coerceIn(0f, 1f)
    val context = LocalContext.current
    val request =
        remember(artwork) {
            ImageRequest
                .Builder(context)
                .data(artwork)
                .size(96)
                .build()
        }
    Box(modifier = modifier.alpha(visibleAlpha)) {
        AsyncImage(
            model = request,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier =
                Modifier
                    .fillMaxSize()
                    .blur(36.dp)
                    .alpha(0.22f),
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun CollapsedPlayerContent(
    playerState: PlayerState,
    alpha: Float,
    enabled: Boolean,
    accent: MiniPlayerAccent,
    miniPlayerHeight: Dp,
    onExpand: () -> Unit,
    onPlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onPlaylist: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .height(miniPlayerHeight)
                .clickable(enabled = enabled, onClick = onExpand)
                .padding(start = 64.dp, end = 8.dp)
                .alpha(alpha),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier =
                Modifier
                    .weight(1f),
        ) {
            Text(
                track?.title ?: "No track selected",
                modifier = Modifier.basicMarquee(),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontWeight = FontWeight.Bold,
                fontSize = 16.sp,
            )
            Text(
                track?.artist ?: "Choose music to play",
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = accent.onContainer.copy(alpha = 0.75f),
                fontSize = 11.sp,
            )
        }
        IconButton(
            onClick = onPrevious,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(20.dp))
        }
        IconButton(
            onClick = onPlayPause,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            if (playerState.isBuffering) {
                CircularProgressIndicator(
                    modifier = Modifier.size(20.dp),
                    color = accent.onContainer,
                    strokeWidth = 2.dp,
                )
            } else {
                Icon(
                    if (playerState.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                    contentDescription = "Play or pause",
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        IconButton(
            onClick = onNext,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(20.dp))
        }
        IconButton(
            onClick = onPlaylist,
            modifier = Modifier.size(40.dp),
            enabled = enabled && track != null,
        ) {
            Icon(Icons.Default.QueueMusic, contentDescription = "Queue", modifier = Modifier.size(20.dp))
        }
    }
}

private val MiniCoverSize = 46.dp

@Composable
private fun AnchoredCoverArt(
    artwork: Uri?,
    progress: Float,
    coverAnchorReady: Boolean,
    visible: Boolean,
    miniPlayerHeight: Dp,
    expandedTop: Dp,
    expandedStart: Dp,
    expandedSize: Dp,
    onExpand: () -> Unit,
    onLyrics: () -> Unit,
    modifier: Modifier = Modifier,
) {
    if (!visible) return
    if (!coverAnchorReady) return

    val size = lerp(MiniCoverSize, expandedSize, progress)
    val radius = lerp(14.dp, 34.dp, progress)
    val startX = lerp(12.dp, expandedStart, progress)
    val miniTop = (miniPlayerHeight - MiniCoverSize) / 2
    val top = lerp(miniTop, expandedTop, progress)
    val anchoredToFullscreen = progress >= 0.999f
    val contentScale = if (anchoredToFullscreen) ContentScale.Fit else ContentScale.Crop
    val coverClick = if (progress < 0.5f) onExpand else onLyrics
    val coverClickEnabled = progress < 0.5f || progress > 0.85f
    val coverInteractionSource = remember { MutableInteractionSource() }

    AlbumArt(
        artwork = artwork,
        contentScale = contentScale,
        highQuality = progress > 0.55f,
        modifier =
            modifier
                .padding(start = startX, top = top)
                .size(size)
                .clickable(
                    interactionSource = coverInteractionSource,
                    indication = null,
                    enabled = coverClickEnabled,
                    onClick = coverClick,
                ),
        shape = RoundedCornerShape(radius),
    )
}

@OptIn(ExperimentalAnimationApi::class, ExperimentalFoundationApi::class)
@Composable
private fun ExpandedPlayerContent(
    maxCoverSize: Dp,
    playerState: PlayerState,
    isFavorite: Boolean,
    upperContent: PlayerUpperContent,
    alpha: Float,
    enabled: Boolean,
    progress: Float,
    onMinimize: () -> Unit,
    onSettings: () -> Unit,
    onAddTo: (Track) -> Unit,
    onDeleteTrack: (Track) -> Unit,
    onShareTrack: (Track) -> Unit,
    onAlbum: (Track) -> Unit,
    onArtist: (Track) -> Unit,
    onChannelOutput: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onToggleFavorite: () -> Unit,
    onLyrics: () -> Unit,
    onPlaylist: () -> Unit,
    onExitUpperContent: () -> Unit,
    onSeek: (Long) -> Unit,
    onShuffle: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onCancelSleepTimer: () -> Unit,
    seekAccent: Color,
    onCoverSlotChanged: (LayoutCoordinates) -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var confirmDownload by rememberSaveable { mutableStateOf(false) }
    var showDownloadProgress by rememberSaveable { mutableStateOf(false) }
    var channelDialog by rememberSaveable { mutableStateOf(false) }
    var sleepTimerDialog by rememberSaveable { mutableStateOf(false) }
    var sleepTimerCustomDialog by rememberSaveable { mutableStateOf(false) }
    var channelOutput by rememberSaveable { mutableStateOf(preferences.loadVgmChannelOutput()) }
    val isVgmstreamTrack = track?.isVgmstreamTrack() == true
    val ytmVideoId = track?.uri?.ytmVideoId()
    var downloadProgress by remember { mutableStateOf<YtmDownloadProgress?>(null) }
    var isDownloaded by remember { mutableStateOf(false) }

    DisposableEffect(ytmVideoId) {
        val observer: (YtmDownloadProgress) -> Unit = { progress ->
            if (progress.videoId == ytmVideoId) {
                downloadProgress = progress
                if (progress.state == YtmDownloadProgress.State.Completed) {
                    isDownloaded = true
                } else if (progress.state == YtmDownloadProgress.State.Cancelled || progress.state == YtmDownloadProgress.State.Failed) {
                    isDownloaded = false
                }
            }
        }
        AppEvents.ytmDownloadProgress += observer
        onDispose { AppEvents.ytmDownloadProgress -= observer }
    }

    LaunchedEffect(ytmVideoId, track?.title) {
        downloadProgress = null
        isDownloaded =
            track?.let { currentTrack ->
                withContext(Dispatchers.IO) { YtmDownloadService.isDownloaded(context, currentTrack) }
            } ?: false
        if (isDownloaded && ytmVideoId != null) {
            downloadProgress =
                YtmDownloadProgress(
                    videoId = ytmVideoId,
                    title = track?.title.orEmpty(),
                    state = YtmDownloadProgress.State.Completed,
                )
        }
    }

    if (confirmDelete && track != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.delete_permanently)) },
            text = { Text(stringResource(R.string.delete_tracks_confirm)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDelete = false
                        onDeleteTrack(track)
                    },
                ) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    if (confirmDownload && track != null) {
        AlertDialog(
            onDismissRequest = { confirmDownload = false },
            title = { Text(stringResource(R.string.download)) },
            text = { Text(stringResource(R.string.download_music_confirm)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDownload = false
                        val metadata =
                            AudioMetadata(
                                title = track.title,
                                artist = track.artist,
                                album = track.album,
                                albumArtist = track.artist,
                            )
                        val albumArtUrl = track.albumArtUri?.toString() ?: ""
                        YtmDownloadService.startDownload(context, track, metadata, albumArtUrl)
                    },
                ) {
                    Text(stringResource(R.string.download))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDownload = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
    if (showDownloadProgress && downloadProgress != null) {
        val progressState = downloadProgress!!
        AlertDialog(
            onDismissRequest = { showDownloadProgress = false },
            title = { Text(stringResource(R.string.download_progress)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    LinearProgressIndicator(
                        progress = { progressState.progress.coerceIn(0f, 1f) },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text(
                        text =
                            when (progressState.state) {
                                YtmDownloadProgress.State.Running -> stringResource(R.string.downloading)
                                YtmDownloadProgress.State.Completed -> stringResource(R.string.download_complete)
                                YtmDownloadProgress.State.Cancelled -> stringResource(R.string.download_cancelled)
                                YtmDownloadProgress.State.Failed -> progressState.error ?: stringResource(R.string.download_failed)
                            },
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { showDownloadProgress = false }) {
                    Text(stringResource(R.string.done))
                }
            },
            dismissButton = {
                if (progressState.state == YtmDownloadProgress.State.Running && ytmVideoId != null) {
                    TextButton(onClick = {
                        YtmDownloadService.cancel(context, ytmVideoId)
                        showDownloadProgress = false
                    }) {
                        Text(stringResource(R.string.cancel))
                    }
                }
            },
        )
    }
    if (sleepTimerDialog) {
        SleepTimerDialog(
            remainingMs = playerState.sleepTimerRemainingMs,
            endOfTrack = playerState.sleepTimerEndOfTrack,
            onDismiss = { sleepTimerDialog = false },
            onSelectMinutes = { minutes ->
                sleepTimerDialog = false
                onSetSleepTimer(minutes)
            },
            onSelectEndOfTrack = {
                sleepTimerDialog = false
                onSetSleepTimer(0)
            },
            onCancelTimer = {
                sleepTimerDialog = false
                onCancelSleepTimer()
            },
            onCustom = {
                sleepTimerDialog = false
                sleepTimerCustomDialog = true
            },
        )
    }
    if (sleepTimerCustomDialog) {
        SleepTimerCustomDialog(
            onDismiss = { sleepTimerCustomDialog = false },
            onConfirm = { minutes ->
                sleepTimerCustomDialog = false
                onSetSleepTimer(minutes)
            },
        )
    }
    if (channelDialog) {
        PlayerChannelOutputDialog(
            selectedValue = channelOutput,
            onDismiss = { channelDialog = false },
            onSelect = {
                channelOutput = it
                preferences.saveVgmChannelOutput(it)
                channelDialog = false
            },
        )
    }

    // PlayerSurface layout: five independently sized, non-overlapping regions stacked in a
    // Column. Only Body is flexible (weight = 1f); Header/Metadata/Seekbar/Controls each take
    // their natural (wrap) height, so the whole thing adapts to any screen size, aspect ratio,
    // or system font scale instead of assuming fixed dp values.
    Column(
        modifier =
            modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.statusBars)
                .windowInsetsPadding(WindowInsets.navigationBars)
                .padding(horizontal = PlayerContentHorizontalPadding)
                .alpha(alpha),
    ) {
        AnimatedVisibility(visible = upperContent == PlayerUpperContent.Cover) {
            PlayerHeader(
                enabled = enabled,
                onMinimize = onMinimize,
                downloadSlot = {
                    if (ytmVideoId != null) {
                        Box(contentAlignment = Alignment.Center) {
                            IconButton(
                                onClick = {
                                    if (downloadProgress?.state == YtmDownloadProgress.State.Running) {
                                        showDownloadProgress = true
                                    } else if (isDownloaded) {
                                        showDownloadProgress = true
                                    } else {
                                        confirmDownload = true
                                    }
                                },
                                enabled = enabled,
                            ) {
                                Icon(
                                    if (isDownloaded) Icons.Default.CheckCircle else Icons.Default.Download,
                                    contentDescription =
                                        if (isDownloaded) {
                                            stringResource(R.string.download_complete)
                                        } else {
                                            stringResource(R.string.download)
                                        },
                                )
                            }
                            if (downloadProgress?.state == YtmDownloadProgress.State.Running) {
                                CircularProgressIndicator(
                                    progress = { downloadProgress?.progress?.coerceIn(0f, 1f) ?: 0f },
                                    strokeWidth = 2.dp,
                                    modifier = Modifier.size(36.dp),
                                )
                            }
                        }
                    }
                },
                menuSlot = {
                    Box {
                        IconButton(
                            onClick = { menuExpanded = true },
                            enabled = enabled,
                        ) { Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu)) }
                        BouncyDropdownMenu(
                            expanded = menuExpanded,
                            onDismissRequest = { menuExpanded = false },
                        ) {
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.delete)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    confirmDelete = true
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.share)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onShareTrack)
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.album)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onAlbum)
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.artist)) },
                                enabled = track != null,
                                onClick = {
                                    menuExpanded = false
                                    track?.let(onArtist)
                                },
                            )
                            if (isVgmstreamTrack) {
                                BouncyDropdownMenuItem(
                                    text = { Text(stringResource(R.string.channel_output)) },
                                    onClick = {
                                        menuExpanded = false
                                        channelDialog = true
                                    },
                                )
                            }
                            BouncyDropdownMenuItem(
                                text = { Text(sleepTimerMenuLabel(playerState)) },
                                onClick = {
                                    menuExpanded = false
                                    sleepTimerDialog = true
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.settings)) },
                                onClick = {
                                    menuExpanded = false
                                    onSettings()
                                },
                            )
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth(),
            )
        }

        PlayerBody(
            maxCoverSize = maxCoverSize,
            upperContent = upperContent,
            playerState = playerState,
            enabled = enabled,
            accent = seekAccent,
            onSeek = onSeek,
            onExitUpperContent = onExitUpperContent,
            onQueueTrackClick = onQueueTrackClick,
            onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
            onReplaceCurrentQueue = onReplaceCurrentQueue,
            onCoverSlotChanged = onCoverSlotChanged,
            modifier =
                Modifier
                    .weight(1f)
                    .fillMaxWidth(),
        )

        AnimatedVisibility(visible = upperContent == PlayerUpperContent.Cover) {
            Column(modifier = Modifier.fillMaxWidth()) {
                PlayerMetadata(track = track, modifier = Modifier.fillMaxWidth())
                PlayerCoverActions(
                    enabled = enabled,
                    hasTrack = track != null,
                    hasQueue = playerState.queue.isNotEmpty(),
                    isFavorite = isFavorite,
                    onQueueClick = onPlaylist,
                    onToggleFavorite = onToggleFavorite,
                    onAddTo = { track?.let(onAddTo) },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }

        SeekBar(
            positionMs = playerState.positionMs,
            bufferedPositionMs = playerState.bufferedPositionMs,
            durationMs = playerState.durationMs,
            loading = ytmVideoId != null && playerState.isBuffering && playerState.positionMs <= 0L,
            enabled = enabled,
            accent = seekAccent,
            showBufferedProgress = ytmVideoId != null,
            onSeek = onSeek,
        )
        Controls(
            isPlaying = playerState.isPlaying,
            isBuffering = playerState.isBuffering,
            shuffle = playerState.shuffle,
            repeatMode = playerState.repeatMode,
            hasTrack = track != null,
            enabled = enabled,
            accent = seekAccent,
            onShuffle = onShuffle,
            onPrevious = onPrevious,
            onPlayPause = onPlayPause,
            onNext = onNext,
            onRepeat = onRepeat,
        )
    }
}

/** Shared horizontal inset for the fullscreen player's Header/Body/Metadata regions. */
private val PlayerContentHorizontalPadding = 24.dp

/** Header area: minimize button plus contextual download/menu actions. Wrap height. */
@Composable
private fun PlayerHeader(
    enabled: Boolean,
    onMinimize: () -> Unit,
    downloadSlot: @Composable () -> Unit,
    menuSlot: @Composable () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(top = 18.dp, bottom = 28.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onMinimize, enabled = enabled) {
            Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Minimize", modifier = Modifier.size(34.dp))
        }
        Spacer(Modifier.weight(1f))
        downloadSlot()
        menuSlot()
    }
}

/**
 * Body area: the only flexible region (weight = 1f from the caller), showing Cover, Lyrics,
 * or Playlist as an overlay. Uses AnimatedVisibility instead of AnimatedContent so the parent
 * size never changes and transitions don't bounce.
 *
 * In Cover mode a square slot is reserved sized from the *actual* available constraints and its
 * real position/size is reported up so the anchored cover animation can use it.
 */
@Composable
private fun PlayerBody(
    maxCoverSize: Dp,
    upperContent: PlayerUpperContent,
    playerState: PlayerState,
    enabled: Boolean,
    accent: Color,
    onSeek: (Long) -> Unit,
    onExitUpperContent: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    onCoverSlotChanged: (LayoutCoordinates) -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(modifier = modifier) {
        // Cover — always present; reserved slot measures the target position for AnchoredCoverArt.
        // Use alpha instead of AnimatedVisibility so the slot never loses layout during transitions.
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .alpha(if (upperContent == PlayerUpperContent.Cover) 1f else 0f),
        ) {
            BoxWithConstraints(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                val coverSlotSize = minOf(maxWidth, maxHeight)
                Box(
                    modifier =
                        Modifier
                            .size(maxCoverSize)
                            .onGloballyPositioned(onCoverSlotChanged),
                )
            }
        }

        // Lyrics — overlay, only composed when visible
        if (upperContent == PlayerUpperContent.Lyrics) {
            LyricsContent(
                playerState = playerState,
                enabled = enabled,
                accent = accent,
                onSeek = onSeek,
                onExit = onExitUpperContent,
                modifier = Modifier.fillMaxSize(),
            )
        }

        // Playlist — overlay, only composed when visible
        if (upperContent == PlayerUpperContent.Playlist) {
            PlaylistContent(
                playerState = playerState,
                enabled = enabled,
                onExit = onExitUpperContent,
                onQueueTrackClick = onQueueTrackClick,
                onAddTracksToCurrentQueueRoute = onAddTracksToCurrentQueueRoute,
                onReplaceCurrentQueue = onReplaceCurrentQueue,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

/** Metadata area: title / artist / audio info. Wrap height, only meaningful in Cover mode. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PlayerMetadata(
    track: Track?,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val preferences = remember(context) { MusicPreferences(context) }
    val showAudioInfo = remember { preferences.loadShowAudioInfo() }

    Column(
        modifier = modifier.padding(top = 28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            track?.title ?: "No track selected",
            modifier = Modifier.basicMarquee(),
            fontSize = 24.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            track?.artist ?: "Choose music to play",
            fontSize = 15.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (showAudioInfo) {
            track?.audioInfo?.formatAudioInfo()?.let { info ->
                Text(
                    info,
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 4.dp),
                )
            }
        }
    }
}

/** Queue / favorite / add-to row shown alongside Metadata in Cover mode. */
@Composable
private fun PlayerCoverActions(
    enabled: Boolean,
    hasTrack: Boolean,
    hasQueue: Boolean,
    isFavorite: Boolean,
    onQueueClick: () -> Unit,
    onToggleFavorite: () -> Unit,
    onAddTo: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier =
            modifier
                .padding(top = 12.dp, bottom = 24.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        IconButton(onClick = onQueueClick, enabled = enabled && hasQueue) {
            Icon(Icons.Default.QueueMusic, contentDescription = "Queue", modifier = Modifier.size(32.dp))
        }
        IconButton(onClick = onToggleFavorite, enabled = enabled && hasTrack) {
            Icon(
                if (isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                contentDescription = "Favorite",
                modifier = Modifier.size(34.dp),
            )
        }
        IconButton(onClick = onAddTo, enabled = enabled && hasTrack) {
            Icon(Icons.Default.Add, contentDescription = "Add to", modifier = Modifier.size(36.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun LyricsContent(
    playerState: PlayerState,
    enabled: Boolean,
    accent: Color,
    onSeek: (Long) -> Unit,
    onExit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val track = playerState.currentTrack
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val lyricsProvider = remember { LrclibLyricsProvider() }
    val lyricsRepository = remember(context) { LyricsRepository(context) }
    var selectedLyrics by remember(track?.id) { mutableStateOf(playerState.lyrics) }
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var showSearchSheet by rememberSaveable { mutableStateOf(false) }
    var searchQuery by rememberSaveable(track?.id) { mutableStateOf(track?.title.orEmpty()) }
    var searchLoading by rememberSaveable { mutableStateOf(false) }
    var searchResults by remember { mutableStateOf(emptyList<LyricsSearchResult>()) }
    val visibleLyrics = selectedLyrics ?: playerState.lyrics

    LaunchedEffect(playerState.lyrics, track?.id) {
        if (selectedLyrics == null) {
            selectedLyrics = playerState.lyrics
        }
    }

    fun searchLyrics(query: String) {
        if (query.isBlank()) {
            searchResults = emptyList()
            return
        }
        searchLoading = true
        coroutineScope.launch {
            searchResults = lyricsProvider.searchResults(query)
            searchLoading = false
        }
    }

    if (showSearchSheet) {
        LyricsSearchSheet(
            query = searchQuery,
            loading = searchLoading,
            results = searchResults,
            onQueryChange = {
                searchQuery = it
            },
            onDismiss = { showSearchSheet = false },
            onResultClick = {
                selectedLyrics = it.lyrics
                showSearchSheet = false
            },
            onSearch = { searchLyrics(searchQuery) },
        )
    }

    Column(modifier = modifier) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(top = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onExit, enabled = enabled) {
                Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Show cover", modifier = Modifier.size(34.dp))
            }
            Column(
                modifier = Modifier.weight(1f),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    track?.title ?: "No track selected",
                    modifier = Modifier.basicMarquee(),
                    fontSize = 24.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    track?.artist ?: "",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Box {
                FilledIconButton(
                    onClick = { menuExpanded = true },
                    shape = CircleShape,
                    enabled = enabled && track != null,
                ) {
                    Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.menu))
                }
                BouncyDropdownMenu(
                    expanded = menuExpanded,
                    onDismissRequest = { menuExpanded = false },
                ) {
                    val currentLyrics = visibleLyrics
                    val isLocalLyrics = currentLyrics?.source == LyricsRepository.LOCAL_SOURCE
                    if (currentLyrics != null) {
                        BouncyDropdownMenuItem(
                            text = {
                                Text(
                                    stringResource(
                                        if (isLocalLyrics) R.string.delete_lyric else R.string.download_lyric,
                                    ),
                                )
                            },
                            onClick = {
                                menuExpanded = false
                                val currentTrack = track ?: return@BouncyDropdownMenuItem
                                coroutineScope.launch {
                                    if (isLocalLyrics) {
                                        if (lyricsRepository.deleteLocal(currentTrack)) {
                                            selectedLyrics = null
                                        }
                                    } else if (lyricsRepository.saveLocal(currentTrack, currentLyrics)) {
                                        selectedLyrics = currentLyrics.copy(source = LyricsRepository.LOCAL_SOURCE)
                                    }
                                }
                            },
                        )
                    }
                    BouncyDropdownMenuItem(
                        text = { Text(stringResource(R.string.search_lyric)) },
                        onClick = {
                            menuExpanded = false
                            showSearchSheet = true
                            searchQuery = track?.title.orEmpty()
                            searchLyrics(searchQuery)
                        },
                    )
                }
            }
        }
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(bottom = 28.dp),
            contentAlignment = Alignment.Center,
        ) {
            when {
                playerState.lyricsLoading -> {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        CircularProgressIndicator()

                        Text(
                            text = stringResource(R.string.loading_lyric),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }

                visibleLyrics != null -> {
                    LyricsRenderer(
                        lyrics = visibleLyrics,
                        positionMs = playerState.positionMs,
                        accent = accent,
                        onTimestampClick = onSeek,
                        modifier = Modifier.fillMaxSize(),
                    )
                }

                else -> {
                    Text(stringResource(R.string.no_lyric_found), fontSize = 24.sp, color = MaterialTheme.colorScheme.onSurface)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LyricsSearchSheet(
    query: String,
    loading: Boolean,
    results: List<LyricsSearchResult>,
    onQueryChange: (String) -> Unit,
    onDismiss: () -> Unit,
    onResultClick: (LyricsSearchResult) -> Unit,
    onSearch: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(start = 20.dp, end = 20.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Column {
                Text(
                    text = stringResource(R.string.search_lyric),
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                )

                Text(
                    text = stringResource(R.string.search_lyric_description),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                OutlinedTextField(
                    value = query,
                    onValueChange = onQueryChange,
                    modifier = Modifier.weight(1f),
                    singleLine = true,
                    shape = RoundedCornerShape(28.dp),
                    placeholder = {
                        Text("Track / Artist")
                    },
                    keyboardOptions =
                        KeyboardOptions(
                            imeAction = ImeAction.Search,
                        ),
                    keyboardActions =
                        KeyboardActions(
                            onSearch = { onSearch() },
                        ),
                )

                FilledIconButton(
                    onClick = { onSearch() },
                ) {
                    Icon(Icons.Default.Search, null)
                }
            }
            when {
                loading -> {
                    Box(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .height(220.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            CircularProgressIndicator()

                            Text(
                                text = stringResource(R.string.loading_lyric),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                results.isEmpty() -> {
                    Box(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .height(220.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Icon(
                                Icons.Default.LibraryMusic,
                                null,
                                modifier = Modifier.size(64.dp),
                            )

                            Spacer(Modifier.height(16.dp))

                            Text(
                                stringResource(R.string.no_lyric_found),
                                style = MaterialTheme.typography.titleMedium,
                            )

                            Text(
                                stringResource(R.string.no_lyric_found_description),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                else -> {
                    LazyColumn(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .heightIn(max = 500.dp),
                        contentPadding = PaddingValues(vertical = 4.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        items(
                            results,
                            key = { "${it.id}-${it.title}-${it.artist}" },
                        ) { result ->
                            LyricsSearchResultRow(
                                result = result,
                                onClick = {
                                    onResultClick(result)
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LyricsSearchResultRow(
    result: LyricsSearchResult,
    onClick: () -> Unit,
) {
    ElevatedCard(
        onClick = onClick,
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
    ) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                shape = CircleShape,
                color = MaterialTheme.colorScheme.primaryContainer,
                modifier = Modifier.size(52.dp),
            ) {
                Icon(
                    Icons.Default.MusicNote,
                    contentDescription = null,
                    modifier = Modifier.padding(12.dp),
                )
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text =
                        result.title.ifBlank {
                            stringResource(R.string.track)
                        },
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                Text(
                    text = result.artist,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                if (result.album.isNotBlank()) {
                    Text(
                        text = result.album,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            Column(
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (result.lyrics.lines.any { it.startMs != null }) {
                    AssistChip(
                        onClick = {},
                        enabled = false,
                        label = {
                            Text("Synced")
                        },
                    )
                }

                Surface(
                    shape = RoundedCornerShape(50),
                    color = MaterialTheme.colorScheme.secondaryContainer,
                ) {
                    Text(
                        text = formatDuration(result.durationMs),
                        modifier =
                            Modifier.padding(
                                horizontal = 10.dp,
                                vertical = 4.dp,
                            ),
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalAnimationApi::class)
@Composable
private fun PlaylistContent(
    playerState: PlayerState,
    enabled: Boolean,
    onExit: () -> Unit,
    onQueueTrackClick: (Track) -> Unit,
    onAddTracksToCurrentQueueRoute: () -> Unit,
    onReplaceCurrentQueue: (List<Track>) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val currentTrackId = playerState.currentTrack?.id
    var menuExpanded by rememberSaveable { mutableStateOf(false) }
    var sortMenuExpanded by rememberSaveable { mutableStateOf(false) }
    var editMode by rememberSaveable { mutableStateOf(false) }
    var selectedTrackIds by rememberSaveable { mutableStateOf(emptyList<Long>()) }
    var sortMode by rememberSaveable { mutableStateOf(PlayerQueueSort.Custom) }
    val sortedQueue =
        remember(playerState.queue, sortMode) {
            when (sortMode) {
                PlayerQueueSort.Custom -> {
                    playerState.queue
                }

                PlayerQueueSort.DateAdded -> {
                    playerState.queue.sortedByDescending { it.dateAddedMs }
                }

                PlayerQueueSort.Name -> {
                    playerState.queue.sortedBy { it.title.lowercase() }
                }

                PlayerQueueSort.Artist -> {
                    playerState.queue.sortedWith(
                        compareBy<Track> { it.artist.lowercase() }.thenBy { it.title.lowercase() },
                    )
                }
            }
        }
    val activeIndex = sortedQueue.indexOfFirst { it.id == currentTrackId }
    val activeCount = if (activeIndex >= 0) activeIndex + 1 else 0
    val allSelected = sortedQueue.isNotEmpty() && selectedTrackIds.size == sortedQueue.size
    val reorderableLazyListState =
        rememberReorderableLazyListState(listState) { from, to ->
            val fromIndex = from.index
            val toIndex = to.index
            if (editMode && fromIndex in sortedQueue.indices && toIndex in sortedQueue.indices && fromIndex != toIndex) {
                val reorderedQueue =
                    sortedQueue.toMutableList().apply {
                        add(toIndex, removeAt(fromIndex))
                    }
                sortMode = PlayerQueueSort.Custom
                onReplaceCurrentQueue(reorderedQueue)
            }
        }

    fun toggleTrack(track: Track) {
        selectedTrackIds =
            if (track.id in selectedTrackIds) {
                selectedTrackIds - track.id
            } else {
                selectedTrackIds + track.id
            }
    }

    fun enterEditMode(track: Track? = null) {
        editMode = true
        if (track != null && selectedTrackIds.isEmpty()) {
            selectedTrackIds = listOf(track.id)
        }
    }

    fun exitEditMode() {
        editMode = false
        selectedTrackIds = emptyList()
    }

    BackHandler(enabled = editMode) {
        exitEditMode()
    }

    LaunchedEffect(currentTrackId, sortedQueue) {
        val activeIndex = sortedQueue.indexOfFirst { it.id == currentTrackId }
        if (activeIndex >= 0) {
            listState.scrollToItem(activeIndex)
            withFrameNanos { }
            val layoutInfo = listState.layoutInfo
            val activeItem = layoutInfo.visibleItemsInfo.firstOrNull { it.index == activeIndex }
            if (activeItem != null) {
                val viewportCenter = (layoutInfo.viewportStartOffset + layoutInfo.viewportEndOffset) / 2
                val itemCenter = activeItem.offset + activeItem.size / 2
                listState.scrollBy((itemCenter - viewportCenter).toFloat())
            }
        }
    }

    LaunchedEffect(sortedQueue) {
        val visibleIds = sortedQueue.map { it.id }.toSet()
        selectedTrackIds = selectedTrackIds.filter { it in visibleIds }
        if (editMode && sortedQueue.isEmpty()) {
            exitEditMode()
        }
    }

    Column(modifier = modifier) {
        AnimatedContent(
            targetState = editMode,
            transitionSpec = { fadeIn(tween(180)) togetherWith fadeOut(tween(140)) },
            label = "playlist-edit-top-bar",
        ) { editing ->
            Row(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(top = 18.dp, bottom = 18.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (editing) {
                    IconButton(
                        onClick = {
                            selectedTrackIds =
                                if (allSelected) {
                                    emptyList()
                                } else {
                                    sortedQueue.map { it.id }
                                }
                        },
                        enabled = enabled && sortedQueue.isNotEmpty(),
                    ) {
                        Icon(
                            if (allSelected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = stringResource(if (allSelected) R.string.unselect_all else R.string.select_all),
                        )
                    }
                    Text(
                        text =
                            if (selectedTrackIds.isEmpty()) {
                                stringResource(R.string.select_track)
                            } else {
                                stringResource(R.string.selected_count_plain, selectedTrackIds.size)
                            },
                        modifier = Modifier.weight(1f),
                        textAlign = TextAlign.Center,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                    )
                    IconButton(
                        onClick = {
                            val selected = selectedTrackIds.toSet()
                            onReplaceCurrentQueue(playerState.queue.filterNot { it.id in selected })
                            exitEditMode()
                        },
                        enabled = enabled && selectedTrackIds.isNotEmpty(),
                    ) {
                        Icon(Icons.Default.Delete, contentDescription = stringResource(R.string.delete))
                    }
                } else {
                    IconButton(onClick = onExit, enabled = enabled) {
                        Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Show player", modifier = Modifier.size(34.dp))
                    }
                    Column(
                        modifier = Modifier.weight(1f),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text("Playlist", fontSize = 24.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                        Text(
                            stringResource(R.string.tracks_count, playerState.queue.size),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                        )
                    }
                    Box {
                        IconButton(onClick = { menuExpanded = true }, enabled = enabled) {
                            Icon(Icons.Default.MoreVert, contentDescription = stringResource(R.string.playlist_menu))
                        }
                        BouncyDropdownMenu(
                            expanded = menuExpanded,
                            onDismissRequest = { menuExpanded = false },
                        ) {
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.add)) },
                                enabled = true,
                                onClick = {
                                    menuExpanded = false
                                    onAddTracksToCurrentQueueRoute()
                                },
                            )
                            BouncyDropdownMenuItem(
                                text = { Text(stringResource(R.string.edit)) },
                                enabled = sortedQueue.isNotEmpty(),
                                onClick = {
                                    menuExpanded = false
                                    enterEditMode()
                                },
                            )
                        }
                    }
                }
            }
        }
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box {
                TextButton(
                    onClick = { sortMenuExpanded = true },
                    enabled = enabled && !editMode,
                ) {
                    Icon(
                        Icons.Default.Sort,
                        contentDescription = null,
                        modifier = Modifier.padding(end = 12.dp),
                    )
                    Text(playerQueueSortLabel(sortMode))
                }
                BouncyDropdownMenu(
                    expanded = sortMenuExpanded,
                    onDismissRequest = { sortMenuExpanded = false },
                ) {
                    PlayerQueueSort.entries.forEach { sort ->
                        BouncyDropdownMenuItem(
                            text = { Text(playerQueueSortLabel(sort)) },
                            onClick = {
                                sortMode = sort
                                sortMenuExpanded = false
                            },
                        )
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = "$activeCount/${sortedQueue.size}",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
            )
        }
        if (sortedQueue.isEmpty()) {
            Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Text("No playlist", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 22.sp)
            }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                state = listState,
                contentPadding =
                    androidx.compose.foundation.layout
                        .PaddingValues(bottom = 28.dp),
            ) {
                itemsIndexed(sortedQueue, key = { _, track -> track.id }) { index, track ->
                    val selected = track.id == playerState.currentTrack?.id
                    if (editMode) {
                        ReorderableItem(reorderableLazyListState, key = track.id) { isDragging ->
                            val reorderScope = this
                            Surface(
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .animateItem(),
                                shape = RoundedCornerShape(0.dp),
                                color = Color.Transparent,
                                tonalElevation = if (isDragging) 6.dp else 0.dp,
                            ) {
                                QueueTrackRow(
                                    index = index + 1,
                                    track = track,
                                    selected = selected,
                                    editMode = true,
                                    checked = track.id in selectedTrackIds,
                                    showDivider = index != sortedQueue.lastIndex,
                                    enabled = enabled,
                                    dragHandleModifier = with(reorderScope) { Modifier.draggableHandle() },
                                    onClick = { toggleTrack(track) },
                                    onLongClick = { },
                                )
                            }
                        }
                    } else {
                        QueueTrackRow(
                            index = index + 1,
                            track = track,
                            selected = selected,
                            editMode = false,
                            checked = false,
                            showDivider = index != sortedQueue.lastIndex,
                            enabled = enabled,
                            dragHandleModifier = Modifier,
                            onClick = { onQueueTrackClick(track) },
                            onLongClick = { enterEditMode(track) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun playerQueueSortLabel(sort: PlayerQueueSort): String =
    when (sort) {
        PlayerQueueSort.Custom -> stringResource(R.string.custom_order)
        PlayerQueueSort.DateAdded -> stringResource(R.string.date_added)
        PlayerQueueSort.Name -> stringResource(R.string.name)
        PlayerQueueSort.Artist -> stringResource(R.string.artist)
    }

@OptIn(ExperimentalAnimationApi::class, ExperimentalFoundationApi::class)
@Composable
private fun QueueTrackRow(
    index: Int,
    track: Track,
    selected: Boolean,
    editMode: Boolean,
    checked: Boolean,
    showDivider: Boolean,
    enabled: Boolean,
    dragHandleModifier: Modifier,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .combinedClickable(
                        enabled = enabled,
                        onClick = onClick,
                        onLongClick = onLongClick,
                    ).padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier.size(width = 34.dp, height = 48.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                AnimatedContent(
                    targetState = editMode,
                    transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(120)) },
                    label = "queue-row-selection",
                ) { editing ->
                    if (editing) {
                        Icon(
                            if (checked) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (checked) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    } else {
                        Text(
                            text = index.toString(),
                            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 16.sp,
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                        )
                    }
                }
            }
            AlbumArt(track.albumArtUri, Modifier.size(48.dp), RoundedCornerShape(12.dp))
            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .padding(start = 12.dp),
            ) {
                Text(
                    track.title,
                    color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontSize = 17.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                )
                Text(
                    track.artist,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontSize = 13.sp,
                )
            }
            AnimatedContent(
                targetState = editMode,
                transitionSpec = { fadeIn(tween(160)) togetherWith fadeOut(tween(120)) },
                label = "queue-row-trailing",
            ) { editing ->
                if (editing) {
                    Box(
                        modifier =
                            dragHandleModifier
                                .padding(start = 8.dp)
                                .size(40.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Default.DragIndicator,
                            contentDescription = null,
                            modifier = Modifier.size(24.dp),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                } else {
                    Text(
                        formatDuration(track.durationMs),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 13.sp,
                        modifier = Modifier.padding(start = 8.dp),
                    )
                }
            }
        }
        if (showDivider) {
            HorizontalDivider(
                modifier = Modifier.padding(start = 58.dp),
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.45f),
            )
        }
    }
}

@Composable
private fun SeekBar(
    positionMs: Long,
    bufferedPositionMs: Long,
    durationMs: Long,
    loading: Boolean,
    enabled: Boolean,
    accent: Color,
    showBufferedProgress: Boolean,
    onSeek: (Long) -> Unit,
) {
    val onSurface = MaterialTheme.colorScheme.onSurface
    val density = LocalDensity.current
    var dragging by remember { mutableStateOf(false) }
    var sliderValue by remember { mutableFloatStateOf(positionMs.coerceAtLeast(0L).toFloat()) }
    var loadingPhase by remember { mutableFloatStateOf(0f) }
    val safeDuration = durationMs.coerceAtLeast(0L)
    val displayPosition = if (dragging) sliderValue.roundToLong() else positionMs

    LaunchedEffect(positionMs, safeDuration, dragging) {
        if (!dragging) {
            sliderValue = positionMs.coerceIn(0L, safeDuration.coerceAtLeast(1L)).toFloat()
        }
    }

    LaunchedEffect(loading) {
        if (!loading) {
            loadingPhase = 0f
            return@LaunchedEffect
        }
        while (true) {
            val frameMs = withFrameNanos { it / 1_000_000L }
            loadingPhase = (frameMs % 1200L) / 1200f
        }
    }

    Column(modifier = Modifier.fillMaxWidth()) {
        Canvas(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .height(24.dp)
                    .pointerInput(enabled, safeDuration) {
                        if (!enabled || safeDuration <= 0L) return@pointerInput
                        awaitEachGesture {
                            val down = awaitFirstDown()
                            dragging = true

                            fun updateValue(x: Float) {
                                val width = size.width.toFloat().coerceAtLeast(1f)
                                sliderValue =
                                    ((x.coerceIn(0f, width) / width) * safeDuration).coerceIn(
                                        0f,
                                        safeDuration.toFloat(),
                                    )
                            }

                            updateValue(down.position.x)
                            drag(down.id) { change ->
                                updateValue(change.position.x)
                                change.consume()
                            }
                            dragging = false
                            onSeek(sliderValue.roundToLong().coerceIn(0L, safeDuration))
                        }
                    },
        )
        {
            val trackHeight = with(density) { 4.dp.toPx() }
            val thumbRadius = with(density) { 5.dp.toPx() }
            val centerY = size.height / 2f
            val progress =
                if (safeDuration > 0L) {
                    (sliderValue / safeDuration.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                }
            val bufferedProgress =
                if (safeDuration > 0L) {
                    (bufferedPositionMs.coerceAtLeast(positionMs) / safeDuration.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                }
            val thumbX = size.width * progress
            val bufferedX = size.width * bufferedProgress
            val activeColor = if (enabled && safeDuration > 0L) accent else onSurface.copy(alpha = 0.35f)
            val inactiveColor = if (enabled && safeDuration > 0L) accent.copy(alpha = 0.18f) else onSurface.copy(alpha = 0.15f)

            drawLine(
                color = onSurface.copy(alpha = 0.15f),
                start = Offset(0f, centerY),
                end = Offset(size.width, centerY),
                strokeWidth = trackHeight,
                cap = StrokeCap.Round,
            )
            if (loading && enabled) {
                val segmentWidth = size.width * 0.28f
                val startX = ((size.width + segmentWidth) * loadingPhase) - segmentWidth
                drawLine(
                    color = Color.White.copy(alpha = 0.72f),
                    start = Offset(startX.coerceIn(0f, size.width), centerY),
                    end = Offset((startX + segmentWidth).coerceIn(0f, size.width), centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            if (showBufferedProgress) {
                drawLine(
                    color = Color.White.copy(alpha = if (enabled && safeDuration > 0L) 0.62f else 0.18f),
                    start = Offset(0f, centerY),
                    end = Offset(bufferedX, centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            if (progress < 0.995f && bufferedProgress <= progress + 0.01f && enabled && safeDuration > 0L) {
                drawLine(
                    color = inactiveColor,
                    start = Offset(thumbX, centerY),
                    end = Offset((thumbX + with(density) { 18.dp.toPx() }).coerceAtMost(size.width), centerY),
                    strokeWidth = trackHeight,
                    cap = StrokeCap.Round,
                )
            }
            drawLine(
                color = activeColor,
                start = Offset(0f, centerY),
                end = Offset(thumbX, centerY),
                strokeWidth = trackHeight,
                cap = StrokeCap.Round,
            )
            drawCircle(
                color = activeColor,
                radius = thumbRadius,
                center = Offset(thumbX, centerY),
            )
        }
        Row(Modifier.fillMaxWidth()) {
            Text(formatDuration(displayPosition), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.weight(1f))
            Text(formatDuration(durationMs), color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Controls(
    isPlaying: Boolean,
    isBuffering: Boolean,
    shuffle: Boolean,
    repeatMode: Int,
    hasTrack: Boolean,
    enabled: Boolean,
    accent: Color,
    onShuffle: () -> Unit,
    onPrevious: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    onRepeat: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(top = 16.dp, bottom = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        AccentOptionButton(
            active = shuffle,
            enabled = enabled && hasTrack,
            accent = accent,
            onClick = onShuffle,
        ) {
            Icon(Icons.Default.Shuffle, contentDescription = "Shuffle")
        }
        IconButton(onClick = onPrevious, enabled = enabled && hasTrack) {
            Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(38.dp))
        }
        IconButton(onClick = onPlayPause, enabled = enabled && hasTrack, modifier = Modifier.size(72.dp)) {
            if (isBuffering) {
                CircularProgressIndicator(
                    modifier = Modifier.size(54.dp),
                    color = accent,
                    strokeWidth = 4.dp,
                )
            } else {
                Icon(
                    if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                    contentDescription = "Play or pause",
                    modifier = Modifier.size(54.dp),
                )
            }
        }
        IconButton(onClick = onNext, enabled = enabled && hasTrack) {
            Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(38.dp))
        }
        AccentOptionButton(
            active = repeatMode != Player.REPEAT_MODE_OFF,
            enabled = enabled && hasTrack,
            accent = accent,
            onClick = onRepeat,
        ) {
            Icon(
                if (repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                contentDescription =
                    when (repeatMode) {
                        Player.REPEAT_MODE_ONE -> "Repeat one"
                        Player.REPEAT_MODE_ALL -> "Repeat all"
                        else -> "Repeat off"
                    },
            )
        }
    }
}

@Composable
private fun AccentOptionButton(
    active: Boolean,
    enabled: Boolean,
    accent: Color,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    val contentColor =
        when {
            !enabled -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.38f)
            active -> accent
            else -> MaterialTheme.colorScheme.onSurface
        }
    IconButton(onClick = onClick, enabled = enabled) {
        androidx.compose.runtime.CompositionLocalProvider(
            androidx.compose.material3.LocalContentColor provides contentColor,
            content = content,
        )
    }
}

private fun formatDuration(valueMs: Long): String {
    val totalSeconds = (valueMs / 1000).coerceAtLeast(0)
    val minutes = totalSeconds / 60
    val seconds = totalSeconds % 60
    return "%d:%02d".format(minutes, seconds)
}

private fun AudioInfo.formatAudioInfo(): String? {
    val parts =
        listOfNotNull(
            codec,
            bitDepth?.let { "$it-bit" },
            sampleRate?.let { rate ->
                if (rate >= 1000) {
                    val khz = rate / 1000f
                    if (rate % 1000 == 0) {
                        "${rate / 1000} kHz"
                    } else {
                        "%.1f kHz".format(khz)
                    }
                } else {
                    "$rate Hz"
                }
            },
            bitrate?.let { "${it / 1000} kbps" },
            channels?.let { if (it > 2) "$it channels" else "" },
        ).filter { it.isNotBlank() }
    return parts.takeIf { it.isNotEmpty() }?.joinToString(" • ")
}

private fun Track.isVgmstreamTrack(): Boolean = BuildConfig.IS_VGM_BUILD && uri.scheme.equals("file", ignoreCase = true)

@Composable
private fun PlayerChannelOutputDialog(
    selectedValue: String,
    onDismiss: () -> Unit,
    onSelect: (String) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.channel_output)) },
        text = {
            Column {
                playerChannelOutputOptions.forEach { option ->
                    Row(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { onSelect(option.value) }
                                .padding(horizontal = 12.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val selected = option.value == selectedValue
                        Icon(
                            if (selected) Icons.Default.CheckCircle else Icons.Default.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(24.dp),
                        )
                        Text(
                            text = stringResource(option.labelRes),
                            color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            modifier =
                                Modifier
                                    .weight(1f)
                                    .padding(start = 14.dp),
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

private val sleepTimerPresets = listOf(15, 30, 45, 60)

private fun formatSleepTimer(remainingMs: Long): String {
    val totalSeconds = (remainingMs / 1000L).coerceAtLeast(0L)
    return String.format(Locale.US, "%d:%02d", totalSeconds / 60L, totalSeconds % 60L)
}

@Composable
private fun sleepTimerMenuLabel(playerState: PlayerState): String {
    val remaining = playerState.sleepTimerRemainingMs
    return when {
        remaining > 0L -> stringResource(R.string.sleep_timer_active, formatSleepTimer(remaining))
        playerState.sleepTimerEndOfTrack -> stringResource(R.string.sleep_timer_end_of_track_active)
        else -> stringResource(R.string.sleep_timer)
    }
}

@Composable
private fun SleepTimerRow(
    label: String,
    tint: Color = MaterialTheme.colorScheme.onSurface,
    onClick: () -> Unit,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(8.dp))
                .clickable(onClick = onClick)
                .padding(horizontal = 12.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text = label, color = tint)
    }
}

@Composable
private fun SleepTimerDialog(
    remainingMs: Long,
    endOfTrack: Boolean,
    onDismiss: () -> Unit,
    onSelectMinutes: (Int) -> Unit,
    onSelectEndOfTrack: () -> Unit,
    onCancelTimer: () -> Unit,
    onCustom: () -> Unit,
) {
    val active = remainingMs > 0L || endOfTrack
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sleep_timer)) },
        text = {
            Column {
                if (active) {
                    Text(
                        text =
                            if (endOfTrack) {
                                stringResource(R.string.sleep_timer_end_of_track_active)
                            } else {
                                stringResource(R.string.sleep_timer_active, formatSleepTimer(remainingMs))
                            },
                        color = MaterialTheme.colorScheme.primary,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                }
                sleepTimerPresets.forEach { minutes ->
                    SleepTimerRow(
                        label = stringResource(R.string.sleep_timer_minutes, minutes),
                        onClick = { onSelectMinutes(minutes) },
                    )
                }
                SleepTimerRow(
                    label = stringResource(R.string.sleep_timer_custom),
                    onClick = onCustom,
                )
                SleepTimerRow(
                    label = stringResource(R.string.sleep_timer_end_of_track),
                    onClick = onSelectEndOfTrack,
                )
                if (active) {
                    SleepTimerRow(
                        label = stringResource(R.string.sleep_timer_off),
                        tint = MaterialTheme.colorScheme.error,
                        onClick = onCancelTimer,
                    )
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
private fun SleepTimerCustomDialog(
    onDismiss: () -> Unit,
    onConfirm: (Int) -> Unit,
) {
    var text by rememberSaveable { mutableStateOf("") }
    val minutes = text.toIntOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sleep_timer_custom_title)) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { value -> text = value.filter { it.isDigit() }.take(3) },
                label = { Text(stringResource(R.string.sleep_timer_custom_hint)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            )
        },
        confirmButton = {
            TextButton(
                onClick = { minutes?.let(onConfirm) },
                enabled = minutes != null && minutes > 0,
            ) {
                Text(stringResource(R.string.ok))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        },
    )
}

private suspend fun loadTrackSeedColor(
    context: Context,
    artwork: Uri?,
    trackUri: Uri,
): Int? {
    val cacheKey = "$artwork|$trackUri"
    if (artworkSeedColorCache.containsKey(cacheKey)) {
        return artworkSeedColorCache[cacheKey]
    }

    val seedColor =
        withContext(Dispatchers.IO) {
            artwork?.let { loadSeedColorWithCoil(context, it) }
                ?: loadSeedColorWithCoil(context, trackUri)
                ?: loadEmbeddedSeedColor(context, trackUri)
        }

    artworkSeedColorCache[cacheKey] = seedColor
    return seedColor
}

private suspend fun loadSeedColorWithCoil(
    context: Context,
    uri: Uri,
): Int? {
    return runCatching {
        val request =
            ImageRequest
                .Builder(context)
                .data(uri)
                .size(192)
                .build()
        val result = ImageLoader(context).execute(request) as? SuccessResult
        val image = result?.image ?: return@runCatching null
        val bitmap = image.toBitmap(image.width.coerceAtLeast(1), image.height.coerceAtLeast(1))
        bitmap.toPaletteSeedColor()
    }.getOrNull()
}

private fun loadEmbeddedSeedColor(
    context: Context,
    trackUri: Uri,
): Int? {
    return runCatching {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, trackUri)
            val bytes = retriever.embeddedPicture ?: return@runCatching null
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@runCatching null
            bitmap.toPaletteSeedColor()
        } finally {
            retriever.release()
        }
    }.getOrNull()
}

private fun android.graphics.Bitmap.toPaletteSeedColor(): Int? {
    val palette =
        Palette
            .from(this)
            .maximumColorCount(24)
            .generate()
    return palette.vibrantSwatch?.rgb
        ?: palette.lightVibrantSwatch?.rgb
        ?: palette.darkVibrantSwatch?.rgb
        ?: palette.mutedSwatch?.rgb
        ?: palette.dominantSwatch?.rgb
}

private fun miniPlayerAccentFromSeed(
    seedColor: Int,
    darkTheme: Boolean,
): MiniPlayerAccent {
    val palette = TonalPalette.fromInt(seedColor)
    return if (darkTheme) {
        MiniPlayerAccent(
            primary = Color(palette.tone(70)),
            container = Color(palette.tone(35)),
            onContainer = Color(palette.tone(90)),
            fullscreen = Color(palette.tone(10)),
            onFullscreen = Color(palette.tone(90)),
        )
    } else {
        MiniPlayerAccent(
            primary = Color(palette.tone(40)),
            container = Color(palette.tone(85)),
            onContainer = Color(palette.tone(10)),
            fullscreen = Color(palette.tone(96)),
            onFullscreen = Color(palette.tone(10)),
        )
    }
}
