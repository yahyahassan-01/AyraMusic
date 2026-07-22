package me.ayra.music.ytm

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.util.Log
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import me.ayra.music.util.AppEvents

class YtmLoginActivity : ComponentActivity() {
    private var pageFinished by mutableStateOf(false)
    private var accountSaved = false
    private var redirectedToMusic = false

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                Box(
                    modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background),
                ) {
                    if (!pageFinished) {
                        CircularProgressIndicator(
                            modifier = Modifier.align(Alignment.Center).size(48.dp),
                            color = MaterialTheme.colorScheme.primary,
                        )
                    }
                    AndroidView(
                        factory = { context ->
                            CookieManager.getInstance().apply {
                                setAcceptCookie(true)
                            }
                            WebView(context).apply {
                                settings.javaScriptEnabled = true
                                settings.domStorageEnabled = true
                                settings.userAgentString = YtmRepository.USER_AGENT
                                webViewClient =
                                    object : WebViewClient() {
                                        override fun onPageStarted(
                                            view: WebView?,
                                            url: String?,
                                            favicon: Bitmap?,
                                        ) {
                                            if (url != null && url.startsWith(LOGIN_URL_PREFIX) && !redirectedToMusic) {
                                                redirectedToMusic = true
                                                view?.post { view.loadUrl(MUSIC_URL) }
                                            }
                                        }

                                        override fun shouldInterceptRequest(
                                            view: WebView?,
                                            request: WebResourceRequest?,
                                        ): WebResourceResponse? = super.shouldInterceptRequest(view, request)

                                        override fun shouldOverrideUrlLoading(
                                            view: WebView?,
                                            request: WebResourceRequest?,
                                        ): Boolean {
                                            val url = request?.url?.toString() ?: return false
                                            if (url.startsWith(LOGIN_URL_PREFIX) && !redirectedToMusic) {
                                                redirectedToMusic = true
                                                view?.loadUrl(MUSIC_URL)
                                                return true
                                            }
                                            return false
                                        }

                                        override fun onPageFinished(
                                            view: WebView?,
                                            url: String?,
                                        ) {
                                            pageFinished = true
                                            if (url != null && url.startsWith(MUSIC_URL)) {
                                                tryFinishWithCookie()
                                            }
                                        }
                                    }
                                webChromeClient = WebChromeClient()
                                loadUrl(LOGIN_URL)
                            }
                        },
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
        }
    }

    private fun tryFinishWithCookie() {
        if (accountSaved) return
        val cookie = CookieManager.getInstance().getCookie(MUSIC_URL) ?: return
        if (cookie.isBlank()) return
        accountSaved = true

        val fullCookie =
            listOfNotNull(
                cookie,
                CookieManager.getInstance().getCookie("https://accounts.google.com"),
            ).flatMap { it.split(";") }
                .map(String::trim)
                .filter(String::isNotBlank)
                .distinctBy { it.substringBefore("=") }
                .joinToString("; ")

        if (fullCookie.isBlank()) return

        CoroutineScope(Dispatchers.IO).launch {
            val repo = YtmRepository(applicationContext)
            val accountInfo = repo.refreshAccount(fullCookie)
            repo.close()

            val name = accountInfo?.name.orEmpty()
            val email = accountInfo?.email.orEmpty()
            val thumbnailUrl = accountInfo?.thumbnailUrl

            if (name.isBlank() && email.isBlank()) {
                setResult(RESULT_CANCELED)
                CookieManager.getInstance().apply {
                    removeAllCookies { }
                }
                finish()
            }

            val account =
                YoutubeMusicAccount(
                    name = name,
                    email = email,
                    thumbnailUrl = thumbnailUrl,
                    cookie = fullCookie,
                    selected = true,
                )

            val accountRepo = YtmAccountRepository(applicationContext)
            accountRepo.addAccount(account)

            withContext(Dispatchers.Main) {
                AppEvents.youtubeAccountChanged(Unit)
                val resultIntent =
                    Intent().apply {
                        putExtra(EXTRA_ACCOUNT_NAME, account.name)
                        putExtra(EXTRA_ACCOUNT_EMAIL, account.email)
                    }
                setResult(RESULT_OK, resultIntent)
                CookieManager.getInstance().apply {
                    removeAllCookies { }
                }
                finish()
            }
        }
    }

    companion object {
        private const val TAG = "YTM_LOGIN"
        const val LOGIN_URL = "https://accounts.google.com/ServiceLogin?continue=https://music.youtube.com"
        const val EXTRA_ACCOUNT_NAME = "account_name"
        const val EXTRA_ACCOUNT_EMAIL = "account_email"
        private const val LOGIN_URL_PREFIX = "https://myaccount.google.com/"
        private const val MUSIC_URL = "https://music.youtube.com/"

        fun start(context: Context) {
            context.startActivity(Intent(context, YtmLoginActivity::class.java))
        }
    }
}
