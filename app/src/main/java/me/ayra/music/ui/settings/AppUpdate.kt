package me.ayra.music.ui.settings

import android.content.Context
import android.util.Log
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import me.ayra.music.R
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class AppUpdateInfo(
    val version: String,
    val versionCode: Long,
    val changelogs: String,
    val downloadUrl: String,
    val forceUpdate: Boolean,
    val message: String,
    val minimumVersionCode: Long,
    val isSkipped: Boolean = false,
)

data class AppUpdateState(
    val isChecking: Boolean = false,
    val update: AppUpdateInfo? = null,
)

data class AppUpdateBannerState(
    val update: AppUpdateInfo? = null,
    val onClick: () -> Unit = {},
)

val LocalAppUpdateBannerState =
    staticCompositionLocalOf<AppUpdateBannerState> {
        AppUpdateBannerState()
    }

class AppUpdateRepository(
    context: Context,
) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    private val client =
        OkHttpClient
            .Builder()
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(8, TimeUnit.SECONDS)
            .callTimeout(10, TimeUnit.SECONDS)
            .build()

    suspend fun checkForUpdate(): AppUpdateInfo? =
        withContext(Dispatchers.IO) {
            try {
                val installedVersion = appContext.installedVersion()

                val request =
                    Request
                        .Builder()
                        .url(UPDATE_URL)
                        .header("version", installedVersion.name)
                        .header("versionCode", installedVersion.code.toString())
                        .get()
                        .build()

                client.newCall(request).execute().use { response ->
                    val body = response.body?.string().orEmpty()

                    Log.d(TAG, "Update response code=${response.code}")
                    Log.d(TAG, "Update response body=$body")

                    if (!response.isSuccessful || body.isBlank()) {
                        return@withContext null
                    }

                    val json = JSONObject(body)

                    if (!json.optBoolean("hasUpdate", false)) {
                        return@withContext null
                    }

                    val version = json.optString("version").trim()
                    val versionCode = json.optLong("versionCode", 0L)
                    val minimumVersionCode = json.optLong("minimumVersionCode", 0L)

                    val forceUpdate =
                        json.optBoolean("forceUpdate", false) ||
                            installedVersion.code < minimumVersionCode

                    if (!forceUpdate && versionCode <= installedVersion.code) {
                        return@withContext null
                    }

                    val changelogs =
                        json
                            .optString("changelogs", "")
                            .normalizeChangelog()

                    Log.d(TAG, "Parsed changelogs length=${changelogs.length}")
                    Log.d(TAG, "Parsed changelogs=$changelogs")

                    AppUpdateInfo(
                        version = version,
                        versionCode = versionCode,
                        changelogs = changelogs,
                        downloadUrl = json.optString("download").trim(),
                        forceUpdate = forceUpdate,
                        message = json.optString("message", "").trim(),
                        minimumVersionCode = minimumVersionCode,
                        isSkipped = !forceUpdate && skippedVersion == version,
                    )
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to check update", e)
                null
            }
        }

    fun skipVersion(version: String) {
        prefs
            .edit()
            .putString(KEY_SKIPPED_VERSION, version)
            .apply()
    }

    private val skippedVersion: String?
        get() = prefs.getString(KEY_SKIPPED_VERSION, null)

    private companion object {
        const val TAG = "AppUpdate"
        const val PREF_NAME = "app_update"
        const val UPDATE_URL = "https://ayra.eu.org/project/ayramusic/update"
        const val KEY_SKIPPED_VERSION = "skipped_version"
    }
}

private data class InstalledVersion(
    val name: String,
    val code: Long,
)

private fun Context.installedVersion(): InstalledVersion =
    runCatching {
        val packageInfo =
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    android.content.pm.PackageManager.PackageInfoFlags
                        .of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }

        InstalledVersion(
            name = packageInfo.versionName.orEmpty(),
            code =
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                    packageInfo.longVersionCode
                } else {
                    @Suppress("DEPRECATION")
                    packageInfo.versionCode.toLong()
                },
        )
    }.getOrDefault(
        InstalledVersion(
            name = "",
            code = 0L,
        ),
    )

private fun String.normalizeChangelog(): String =
    trim()
        .replace("\\r\\n", "\n")
        .replace("\\n", "\n")
        .replace("\r\n", "\n")
        .replace("\r", "\n")
        .trim()

@Composable
fun AppUpdateDialog(
    update: AppUpdateInfo,
    onDismiss: () -> Unit,
    onSkipVersion: () -> Unit,
) {
    val uriHandler = LocalUriHandler.current
    val scrollState = rememberScrollState()

    AlertDialog(
        onDismissRequest = {
            if (!update.forceUpdate) {
                onDismiss()
            }
        },
        title = {
            Text(
                text =
                    stringResource(
                        R.string.update_available_title,
                        update.version,
                    ),
            )
        },
        text = {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 80.dp, max = 420.dp)
                        .verticalScroll(scrollState),
            ) {
                if (update.message.isNotBlank()) {
                    Text(
                        text = update.message,
                        color = MaterialTheme.colorScheme.onSurface,
                        style = MaterialTheme.typography.bodyMedium,
                    )

                    Spacer(Modifier.height(14.dp))
                }

                MarkdownText(
                    markdown = update.changelogs,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    if (update.downloadUrl.isNotBlank()) {
                        uriHandler.openUri(update.downloadUrl)
                    }
                },
            ) {
                Text(stringResource(R.string.update_now))
            }
        },
        dismissButton = {
            if (!update.forceUpdate) {
                Row {
                    TextButton(onClick = onSkipVersion) {
                        Text(stringResource(R.string.skip_version))
                    }

                    TextButton(onClick = onDismiss) {
                        Text(stringResource(R.string.cancel))
                    }
                }
            }
        },
    )
}

@Composable
private fun MarkdownText(
    markdown: String,
    modifier: Modifier = Modifier,
) {
    val lines =
        remember(markdown) {
            markdown
                .normalizeMarkdownText()
                .lines()
        }

    if (lines.all { it.isBlank() }) {
        Text(
            modifier = modifier,
            text = stringResource(R.string.update_changelog_empty),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            style = MaterialTheme.typography.bodyMedium,
        )
        return
    }

    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        lines.forEach { rawLine ->
            val line = rawLine.trim()

            if (line.isBlank()) {
                Spacer(Modifier.height(4.dp))
                return@forEach
            }

            val text: String
            val style =
                when {
                    line.startsWith("### ") -> {
                        text = line.removePrefix("### ").trim()
                        MaterialTheme.typography.titleSmall.copy(
                            fontWeight = FontWeight.SemiBold,
                        )
                    }

                    line.startsWith("## ") -> {
                        text = line.removePrefix("## ").trim()
                        MaterialTheme.typography.titleMedium.copy(
                            fontWeight = FontWeight.SemiBold,
                        )
                    }

                    line.startsWith("# ") -> {
                        text = line.removePrefix("# ").trim()
                        MaterialTheme.typography.titleLarge.copy(
                            fontWeight = FontWeight.SemiBold,
                        )
                    }

                    line.startsWith("- ") -> {
                        text = "\u2022 ${line.removePrefix("- ").trim()}"
                        MaterialTheme.typography.bodyMedium
                    }

                    line.startsWith("* ") -> {
                        text = "\u2022 ${line.removePrefix("* ").trim()}"
                        MaterialTheme.typography.bodyMedium
                    }

                    else -> {
                        text = line
                        MaterialTheme.typography.bodyMedium
                    }
                }

            Text(
                text = text.markdownInline(),
                color = MaterialTheme.colorScheme.onSurface,
                style = style,
            )
        }
    }
}

private fun String.normalizeMarkdownText(): String =
    trim()
        .replace("\\r\\n", "\n")
        .replace("\\n", "\n")
        .replace("\r\n", "\n")
        .replace("\r", "\n")
        .trim()

private fun String.markdownInline(): AnnotatedString =
    buildAnnotatedString {
        var index = 0

        while (index < this@markdownInline.length) {
            val start = this@markdownInline.indexOf("**", index)

            if (start < 0) {
                append(this@markdownInline.substring(index))
                break
            }

            append(this@markdownInline.substring(index, start))

            val end = this@markdownInline.indexOf("**", start + 2)

            if (end < 0) {
                append(this@markdownInline.substring(start))
                break
            }

            val boldStart = length
            append(this@markdownInline.substring(start + 2, end))
            addStyle(
                style = SpanStyle(fontWeight = FontWeight.SemiBold),
                start = boldStart,
                end = length,
            )

            index = end + 2
        }
    }
