package me.ayra.music

import android.app.PendingIntent
import android.content.Intent
import android.os.Bundle
import androidx.media3.common.C
import androidx.media3.common.AudioAttributes
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Custom session commands the app uses to drive the sleep timer inside the service. */
object SleepTimer {
    const val ACTION_SET = "me.ayra.music.SLEEP_TIMER_SET"
    const val ACTION_CANCEL = "me.ayra.music.SLEEP_TIMER_CANCEL"

    /** Minutes to run; 0 or less means "stop at the end of the current track". */
    const val ARG_MINUTES = "minutes"

    fun command(action: String): SessionCommand = SessionCommand(action, Bundle.EMPTY)
}

class MusicPlaybackService : MediaSessionService() {
    private var mediaSession: MediaSession? = null
    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var sleepTimerJob: Job? = null
    private var sleepAtEndOfTrack = false

    override fun onCreate() {
        super.onCreate()
        val player = createSessionPlayer()
        mediaSession = MediaSession.Builder(this, player)
            .setSessionActivity(playerActivityPendingIntent())
            .setCallback(playbackSessionCallback())
            .build()
        me.ayra.music.widget.WidgetSync.attach(this, player)
        player.addListener(
            object : Player.Listener {
                override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                    if (!playWhenReady &&
                        sleepAtEndOfTrack &&
                        reason == Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM
                    ) {
                        clearSleepTimer()
                    }
                }

                override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                    // The track ended before the scheduled pause landed: stop on the boundary.
                    if (sleepAtEndOfTrack && reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) {
                        mediaSession?.player?.pause()
                        clearSleepTimer()
                    }
                }
            },
        )
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = mediaSession

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        if (me.ayra.music.util.MusicPreferences(this).loadStopOnTaskRemoved()) {
            player?.stop()
            stopSelf()
            return
        }
        if (player == null || !player.playWhenReady) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        clearSleepTimer()
        serviceScope.cancel()
        mediaSession?.run {
            player.release()
            release()
        }
        mediaSession = null
        super.onDestroy()
    }

    private fun setSleepTimer(minutes: Int) {
        val player = mediaSession?.player ?: return
        clearSleepTimer()
        if (minutes <= 0) {
            sleepAtEndOfTrack = true
            val remaining = player.duration - player.currentPosition
            if (remaining > 0L) {
                sleepTimerJob =
                    serviceScope.launch {
                        delay(remaining)
                        sleepTimerJob = null
                        if (sleepAtEndOfTrack) {
                            mediaSession?.player?.pause()
                            sleepAtEndOfTrack = false
                        }
                    }
            }
            return
        }
        sleepTimerJob =
            serviceScope.launch {
                delay(minutes.coerceIn(1, 24 * 60).toLong() * 60_000L)
                mediaSession?.player?.pause()
                sleepTimerJob = null
            }
    }

    private fun clearSleepTimer() {
        sleepTimerJob?.cancel()
        sleepTimerJob = null
        sleepAtEndOfTrack = false
    }

    private fun playerActivityPendingIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .putExtra(EXTRA_OPEN_FULLSCREEN_PLAYER, true)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    @UnstableApi
    private fun playbackSessionCallback(): MediaSession.Callback {
        return object : MediaSession.Callback {
            override fun onPlaybackResumption(
                mediaSession: MediaSession,
                controller: MediaSession.ControllerInfo,
                isForPlayback: Boolean,
            ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
                return Futures.immediateFuture(emptyResumptionItems())
            }

            override fun onCustomCommand(
                session: MediaSession,
                controller: MediaSession.ControllerInfo,
                customCommand: SessionCommand,
                args: Bundle,
            ): ListenableFuture<SessionResult> {
                return when (customCommand.customAction) {
                    SleepTimer.ACTION_SET -> {
                        setSleepTimer(args.getInt(SleepTimer.ARG_MINUTES, 0))
                        Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                    }

                    SleepTimer.ACTION_CANCEL -> {
                        clearSleepTimer()
                        Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                    }

                    else -> Futures.immediateFuture(SessionResult(SessionResult.RESULT_ERROR_NOT_SUPPORTED))
                }
            }

            @Deprecated("Media3 calls the overload with isForPlayback on current versions")
            override fun onPlaybackResumption(
                mediaSession: MediaSession,
                controller: MediaSession.ControllerInfo,
            ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> {
                return Futures.immediateFuture(emptyResumptionItems())
            }
        }
    }

    @UnstableApi
    private fun emptyResumptionItems(): MediaSession.MediaItemsWithStartPosition {
        return MediaSession.MediaItemsWithStartPosition(
            emptyList<MediaItem>(),
            C.INDEX_UNSET,
            C.TIME_UNSET,
        )
    }

    private fun createSessionPlayer(): Player {
        val preferences = me.ayra.music.util.MusicPreferences(this)
        return if (BuildConfig.IS_VGM_BUILD) {
            HybridPlayer(this).apply {
                shuffleModeEnabled = preferences.loadShuffleEnabled()
                repeatMode = preferences.loadRepeatMode()
            }
        } else {
            ExoPlayer.Builder(this)
                .setMediaSourceFactory(me.ayra.music.ytm.createYtmMediaSourceFactory(this))
                .build().apply {
                setAudioAttributes(musicAudioAttributes(), true)
                setPlaybackSpeed(preferences.loadPlaybackSpeed())
                shuffleModeEnabled = preferences.loadShuffleEnabled()
                repeatMode = preferences.loadRepeatMode()
            }
        }
    }

    private fun musicAudioAttributes(): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
}
