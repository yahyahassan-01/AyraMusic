package me.ayra.music.ytm

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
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
import me.ayra.music.util.AppEvents
import org.json.JSONObject

class YtmLoginActivity : ComponentActivity() {
    private var pageFinished by mutableStateOf(false)
    private var accountSaved = false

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
                                addJavascriptInterface(AccountBridge(), ACCOUNT_BRIDGE)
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
                                                extractAccountAndFinish(view)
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
        url.startsWith("https://music.youtube.com")

    private fun extractAccountAndFinish(webView: WebView?) {
        if (accountSaved || webView == null) return
        webView.evaluateJavascript(ACCOUNT_SCRIPT, null)
    }

    private inner class AccountBridge {
        @JavascriptInterface
        fun submit(payload: String) {
            runOnUiThread { saveAccountAndFinish(payload) }
        }
    }

    private fun saveAccountAndFinish(payload: String) {
        if (accountSaved) return
        val metadata = runCatching { JSONObject(payload) }.getOrElse { JSONObject() }
        val cookieManager = CookieManager.getInstance()
        val fullCookie =
            listOfNotNull(
                cookieManager.getCookie("https://music.youtube.com"),
                cookieManager.getCookie("https://accounts.google.com"),
            ).flatMap { it.split(";") }
                .map(String::trim)
                .filter(String::isNotBlank)
                .distinctBy { it.substringBefore("=") }
                .joinToString("; ")
        if (fullCookie.isBlank()) return

        val name = metadata.optString("name").ifBlank { "YouTube User" }
        val email = metadata.optString("email").ifBlank { name }
        val thumbnailUrl = metadata.optString("thumbnailUrl").ifBlank { null }

        val account =
            YoutubeMusicAccount(
                name = name,
                email = email,
                thumbnailUrl = thumbnailUrl,
                cookie = fullCookie,
                selected = true,
            )

        val repo = YtmAccountRepository(applicationContext)
        val existing = repo.loadAccounts()
        existing.forEach { repo.removeAccount(it.email) }
        repo.addAccount(account)
        accountSaved = true
        AppEvents.youtubeAccountChanged(Unit)

        val resultIntent =
            Intent().apply {
                putExtra(EXTRA_ACCOUNT_NAME, account.name)
                putExtra(EXTRA_ACCOUNT_EMAIL, account.email)
            }
        setResult(RESULT_OK, resultIntent)
        finish()
    }

    companion object {
        const val LOGIN_URL = "https://accounts.google.com/ServiceLogin?continue=https://music.youtube.com"
        const val EXTRA_ACCOUNT_NAME = "account_name"
        const val EXTRA_ACCOUNT_EMAIL = "account_email"
        private const val ACCOUNT_BRIDGE = "AyraAccount"
        private val ACCOUNT_SCRIPT =
            """
            (() => {
              const find = (value, key) => {
                if (!value || typeof value !== 'object') return null;
                if (Object.prototype.hasOwnProperty.call(value, key)) return value[key];
                for (const child of Object.values(value)) {
                  const found = find(child, key);
                  if (found != null) return found;
                }
                return null;
              };
              const text = value => {
                if (typeof value === 'string') return value;
                if (!value || typeof value !== 'object') return '';
                if (value.simpleText) return value.simpleText;
                if (value.content) return value.content;
                if (Array.isArray(value.runs)) return value.runs.map(run => run.text || '').join('');
                return '';
              };
              const image = value => {
                if (!value || typeof value !== 'object') return '';
                const thumbnails = value.thumbnails || find(value, 'thumbnails');
                if (Array.isArray(thumbnails) && thumbnails.length) return thumbnails[thumbnails.length - 1].url || '';
                return value.url || '';
              };
              const submit = data => window.AyraAccount.submit(JSON.stringify(data));
              const fallback = () => submit({
                name: document.querySelector('[aria-label*="Account"]')?.getAttribute('aria-label') || '',
                email: '',
                thumbnailUrl: document.querySelector('img[src*="googleusercontent"]')?.src || ''
              });
              try {
                const config = window.ytcfg;
                const apiKey = config?.get('INNERTUBE_API_KEY');
                const context = config?.get('INNERTUBE_CONTEXT');
                if (!apiKey || !context) { fallback(); return; }
                fetch('/youtubei/v1/account/account_menu?prettyPrint=false&key=' + encodeURIComponent(apiKey), {
                  method: 'POST',
                  credentials: 'include',
                  headers: {'Content-Type': 'application/json'},
                  body: JSON.stringify({context})
                }).then(response => response.json()).then(data => submit({
                  name: text(find(data, 'accountName')),
                  email: text(find(data, 'email')),
                  thumbnailUrl: image(find(data, 'accountPhoto')) || image(find(data, 'avatar'))
                })).catch(fallback);
              } catch (_) { fallback(); }
            })();
            """.trimIndent()

        fun start(context: Context) {
            context.startActivity(Intent(context, YtmLoginActivity::class.java))
        }
    }
}
