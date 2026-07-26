package me.ayra.music.util

import android.view.KeyEvent
import me.ayra.music.ytm.YtmDownloadProgress
import me.ayra.music.ytm.YtmPlaybackMetadata

class Event<T> {
    private val observers = mutableSetOf<(T) -> Unit>()

    val size: Int get() = synchronized(observers) { observers.size }

    operator fun plusAssign(observer: (T) -> Unit) {
        synchronized(observers) {
            observers.add(observer)
        }
    }

    operator fun minusAssign(observer: (T) -> Unit) {
        synchronized(observers) {
            observers.remove(observer)
        }
    }

    operator fun invoke(value: T) {
        val snapshot = synchronized(observers) { observers.toList() }
        snapshot.forEach { observer -> observer(value) }
    }
}

object AppEvents {
    data class CapturedButton(
        val keyCode: Int,
        val scanCode: Int,
    )

    val youtubeAccountChanged = Event<Unit>()
    val ytmDownloadProgress = Event<YtmDownloadProgress>()
    val ytmPlaybackMetadata = Event<YtmPlaybackMetadata>()
    val buttonPressed = Event<CapturedButton>()
    val rescanLibrary = Event<Unit>()
}
