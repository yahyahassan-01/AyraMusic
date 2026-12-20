package me.ayra.music.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat

/**
 * Keeps the running app in step when the widget toggles a favourite. The widget writes the same
 * database rows the app writes; this broadcast tells a live app to reload them.
 */
object FavoriteSync {
    const val ACTION_FAVORITE_CHANGED = "me.ayra.music.widget.action.FAVORITE_CHANGED"

    fun broadcast(context: Context) {
        runCatching {
            context.applicationContext.sendBroadcast(
                Intent(ACTION_FAVORITE_CHANGED).setPackage(context.packageName),
            )
        }
    }

    fun register(context: Context, onChanged: () -> Unit) {
        val receiver =
            object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    onChanged()
                }
            }
        ContextCompat.registerReceiver(
            context.applicationContext,
            receiver,
            IntentFilter(ACTION_FAVORITE_CHANGED),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }
}
