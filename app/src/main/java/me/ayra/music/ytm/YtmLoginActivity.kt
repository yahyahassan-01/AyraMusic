package me.ayra.music.ytm

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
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

class YtmLoginActivity : ComponentActivity() {
    private var pageFinished by mutableStateOf(false)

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
                            CookieManager.getInstance().apply { setAcceptCookie(true) }
                            WebView(context).apply {
                                settings.javaScriptEnabled = true
                                settings.domStorageEnabled = true
                                settings.userAgentString =
                                    "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
                                webViewClient =
                                    object : WebViewClient() {
                                        override fun onPageStarted(
                                            view: WebView?,
                                            url: String?,
                                            favicon: Bitmap?,
                                        ) {
                                            pageFinished = false
                                        }

                                        override fun onPageFinished(
                                            view: WebView?,
                                            url: String?,
                                        ) {
                                            pageFinished = true
                                            if (url != null && isLoginComplete(url)) {
                                                extractAccountAndFinish()
                                            }
                                        }

                                        override fun shouldOverrideUrlLoading(
                                            view: WebView?,
                                            request: WebResourceRequest?,
                                        ): Boolean = false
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

    private fun isLoginComplete(url: String): Boolean =
        url.startsWith("https://music.youtube.com") ||
            url.startsWith("https://myaccount.google.com") ||
            url.contains("AccountChooser")

    private fun extractAccountAndFinish() {
        val cookieManager = CookieManager.getInstance()
        val cookies = cookieManager.getCookie("https://accounts.google.com") ?: ""
        val sidCookie = extractCookieValue(cookies, "SID")
        val hsidCookie = extractCookieValue(cookies, "HSID")
        val ssidCookie = extractCookieValue(cookies, "SSID")
        val email = extractCookieValue(cookies, "SAPISID") // SAPISID often correlates with email
        val fullCookie = cookieManager.getCookie("https://music.youtube.com") ?: ""

        val account =
            YoutubeMusicAccount(
                name = "YouTube User",
                email = email.ifBlank { "unknown@gmail.com" },
                cookie = fullCookie,
                selected = true,
            )

        val repo = YtmAccountRepository(applicationContext)
        val existing = repo.loadAccounts()
        existing.forEach { repo.removeAccount(it.email) }
        repo.addAccount(account)

        val resultIntent =
            Intent().apply {
                putExtra(EXTRA_ACCOUNT_NAME, account.name)
                putExtra(EXTRA_ACCOUNT_EMAIL, account.email)
            }
        setResult(RESULT_OK, resultIntent)
        finish()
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

    companion object {
        const val LOGIN_URL = "https://accounts.google.com/ServiceLogin?continue=https://music.youtube.com"
        const val EXTRA_ACCOUNT_NAME = "account_name"
        const val EXTRA_ACCOUNT_EMAIL = "account_email"

        fun start(context: Context) {
            context.startActivity(Intent(context, YtmLoginActivity::class.java))
        }
    }
}
