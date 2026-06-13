package me.ayra.ayraproject.google

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.google.android.material.appbar.MaterialToolbar
import me.ayra.ayraproject.storage.AyraSettings
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import kotlin.concurrent.thread

class GoogleBrowserActivity : Activity() {

    private lateinit var webView: WebView
    private var redirectedToMusic = false
    private var postHooksInjected = false
    private var loginPayload: MutableMap<String, String>? = null
    private var loginPosted = false

    private val client = OkHttpClient()

    private val loginUrlPrefix = "https://myaccount.google.com/"
    private val accountsUrl = "https://accounts.google.com"
    private val musicUrl = "https://music.youtube.com/"
    private val trackedHeaders = setOf(
        "authorization",
        "x-goog-authuser",
        "x-goog-visitor-id",
        "x-youtube-bootstrap-logged-in",
        "x-youtube-client-name",
        "x-youtube-client-version"
    )

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AyraSettings.init(applicationContext)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        val toolbar = TextView(this).apply {
            text = "Google Login"
            textSize = 20f
            setPadding(32, 32, 32, 32)
        }

        webView = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
        }

        root.addView(toolbar)
        root.addView(webView)
        setContentView(root)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            allowFileAccess = true
            allowContentAccess = true
            javaScriptCanOpenWindowsAutomatically = true
            loadsImagesAutomatically = true
            mediaPlaybackRequiresUserGesture = false
            setSupportMultipleWindows(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                safeBrowsingEnabled = true
            }
        }

        webView.addJavascriptInterface(RequestLogger(), "AyraRequestLogger")
        webView.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
                super.onPageStarted(view, url, favicon)
                if (url.startsWith(loginUrlPrefix) && !redirectedToMusic) {
                    redirectedToMusic = true
                    Toast.makeText(this@GoogleBrowserActivity, "Google login detected", Toast.LENGTH_SHORT).show()
                    view.post {
                        view.loadUrl(musicUrl)
                    }
                }
            }

            override fun shouldInterceptRequest(
                view: WebView,
                request: WebResourceRequest
            ): WebResourceResponse? {
                captureHeaders(request.requestHeaders)
                return super.shouldInterceptRequest(view, request)
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val url = request.url.toString()
                if (url.startsWith(loginUrlPrefix) && !redirectedToMusic) {
                    redirectedToMusic = true
                    Toast.makeText(this@GoogleBrowserActivity, "Google login detected", Toast.LENGTH_SHORT).show()
                    view.loadUrl(musicUrl)
                    return true
                }
                return false
            }

            override fun onPageFinished(view: WebView, url: String) {
                super.onPageFinished(view, url)
                if (url.startsWith(musicUrl) && !postHooksInjected) {
                    postHooksInjected = true
                    injectPostHooks(view)
                }
                captureCookieAndMaybeSubmit()
            }
        }

        webView.loadUrl(accountsUrl)
    }

    @SuppressLint("AddJavascriptInterface")
    private fun injectPostHooks(view: WebView) {
        val js = """
            (function() {
              if (window.__ayraPostHookInstalled) return;
              window.__ayraPostHookInstalled = true;

              const send = function(payload) {
                try {
                  AyraRequestLogger.onRequest(JSON.stringify(payload));
                } catch (e) {
                  console.log('AyraRequestLogger error', e);
                }
              };
              
              function headersToObject(headers) {
                try {
                  if (!headers) return null;

                  if (headers instanceof Headers) {
                    const obj = {};
                    headers.forEach((value, key) => {
                      obj[key] = value;
                    });
                    return obj;
                  }

                  if (Array.isArray(headers)) {
                    const obj = {};
                    headers.forEach(([k, v]) => obj[k] = v);
                    return obj;
                  }

                  if (typeof headers === 'object') {
                    return headers;
                  }

                  return null;
                } catch (e) {
                  return null;
                }
              }

              const origFetch = window.fetch;
              window.fetch = function(input, init) {
              try {
                const url = typeof input === 'string' ? input : (input && input.url) ? input.url : '';
                const method = ((init && init.method) || (input && input.method) || 'GET').toString().toUpperCase();
            
                if (method === 'POST' && url.indexOf('https://music.youtube.com/') === 0) {
                  const reqHeaders = headersToObject(
                    (init && init.headers) ||
                    (input && input.headers)
                  );
                  send({
                    type: 'fetch',
                    url: url,
                    method: method,
                    headers: reqHeaders
                  });
                }
              } catch (e) {}
              return origFetch.apply(this, arguments);
            };

              const origOpen = XMLHttpRequest.prototype.open;
              const origSend = XMLHttpRequest.prototype.send;
              const origSetRequestHeader = XMLHttpRequest.prototype.setRequestHeader;

              XMLHttpRequest.prototype.open = function(method, url) {
                this.__ayraMethod = method;
                this.__ayraUrl = url;
                this.__ayraHeaders = {};
                return origOpen.apply(this, arguments);
              };

              XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
                try {
                  this.__ayraHeaders = this.__ayraHeaders || {};
                  this.__ayraHeaders[name] = value;
                } catch (e) {}
                return origSetRequestHeader.apply(this, arguments);
              };

              XMLHttpRequest.prototype.send = function(body) {
                try {
                  var method = (this.__ayraMethod || 'GET').toString().toUpperCase();
                  var url = this.__ayraUrl || '';
                  if (method === 'POST' && url.indexOf('https://music.youtube.com/') === 0) {
                    send({
                      type: 'xhr',
                      url: url,
                      method: method,
                      headers: this.__ayraHeaders || {},
                      bodyType: body === null ? 'null' : typeof body
                    });
                  }
                } catch (e) {}
                return origSend.apply(this, arguments);
              };
            })();
        """.trimIndent()

        view.evaluateJavascript(js, null)
    }

    inner class RequestLogger {
        @JavascriptInterface
        fun onRequest(payload: String) {
            Log.d("GoogleBrowser", payload)
            println(payload)
        }
    }

    private fun captureHeaders(headers: Map<String, String>) {
        val current = loginPayload ?: mutableMapOf<String, String>().also { loginPayload = it }
        for ((key, value) in headers) {
            val normalized = key.lowercase()
            if (normalized in trackedHeaders && value.isNotBlank()) {
                current[normalized] = value
            }
        }
    }

    private fun captureCookieAndMaybeSubmit() {
        val cookie = CookieManager.getInstance().getCookie("https://music.youtube.com") ?: return
        val current = loginPayload ?: mutableMapOf<String, String>().also { loginPayload = it }
        if (cookie.isNotBlank()) {
            current["cookie"] = cookie
        }
        if (!loginPosted && current.containsKey("cookie") && trackedHeaders.all { current.containsKey(it) }) {
            loginPosted = true
            val json = JSONObject()
            current.forEach { (key, value) -> json.put(key, value) }
            val payload = json.toString()
            finish()
            postLoginPayload(payload)
        }
    }

    private fun postLoginPayload(payload: String) {
        thread(name = "ayra-google-login") {
            try {
                val serverAddress = AyraSettings.getServerAddress().trim().trimEnd('/')
                val loginEndpoint = "$serverAddress/v1/accounts/login"
                val body = payload.toRequestBody("application/json; charset=utf-8".toMediaType())
                val request = Request.Builder()
                    .url(loginEndpoint)
                    .post(body)
                    .build()
                client.newCall(request).execute().use { response ->
                    Log.d("GoogleBrowser", "login post status=${response.code}")
                }
            } catch (exc: Exception) {
                Log.e("GoogleBrowser", "login post failed", exc)
            }
        }
    }

    /*override fun onBackPressed() {
        if (webView.canGoBack()) {
            webView.goBack()
        } else {
            super.onBackPressed()
        }
    }*/
}
