package me.ayra.music.ytm

import android.content.Context
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File

@UnstableApi
object YtmStreamCache {
    private const val MAX_CACHE_BYTES = 512L * 1024L * 1024L
    private const val MAX_CACHE_AGE_MS = 7L * 24L * 60L * 60L * 1000L
    private const val CACHE_DIR_NAME = "ytm-stream-cache"

    @Volatile
    private var cache: SimpleCache? = null

    fun get(context: Context): SimpleCache {
        val existing = cache
        if (existing != null) return existing
        return synchronized(this) {
            cache ?: SimpleCache(
                cacheDir(context),
                LeastRecentlyUsedCacheEvictor(MAX_CACHE_BYTES),
                StandaloneDatabaseProvider(context.applicationContext),
            ).also { cache = it }
        }
    }

    fun cleanupExpired(context: Context) {
        val cutoff = System.currentTimeMillis() - MAX_CACHE_AGE_MS
        cacheDir(context)
            .walkBottomUp()
            .filter { it.isFile && it.lastModified() in 1 until cutoff }
            .forEach { runCatching { it.delete() } }
    }

    fun sizeBytes(context: Context): Long =
        cacheDir(context)
            .walkBottomUp()
            .filter(File::isFile)
            .sumOf { it.length() }

    fun clear(context: Context) {
        synchronized(this) {
            cache?.release()
            cache = null
        }
        cacheDir(context).deleteRecursively()
    }

    private fun cacheDir(context: Context): File =
        File(context.applicationContext.cacheDir, CACHE_DIR_NAME).apply { mkdirs() }
}
