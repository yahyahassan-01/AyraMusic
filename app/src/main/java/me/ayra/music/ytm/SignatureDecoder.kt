package me.ayra.music.ytm

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import java.util.regex.Pattern

object SignatureDecoder {
    private const val TAG = "SignatureDecoder"
    private var decipherFunction: ((String) -> String)? = null
    private var lastPlayerJsUrl: String? = null

    suspend fun ensureInitialized(playerJsUrl: String?) {
        if (playerJsUrl == null || playerJsUrl == lastPlayerJsUrl) return
        withContext(Dispatchers.IO) {
            try {
                val js = fetchJs(playerJsUrl)
                decipherFunction = parseDecipherFunction(js)
                lastPlayerJsUrl = playerJsUrl
                Log.d(TAG, "Initialized decipher function from $playerJsUrl")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to init decipher: ${e.message}")
            }
        }
    }

    fun decipher(signatureCipher: String): String? {
        val func = decipherFunction ?: return null
        return try {
            val params = parseSignatureCipher(signatureCipher)
            val url = params["url"] ?: return null
            val s = params["s"] ?: return url
            val sp = params["sp"] ?: "sig"
            val decrypted = func(s)
            "$url&$sp=$decrypted"
        } catch (e: Exception) {
            Log.e(TAG, "Decipher failed: ${e.message}")
            null
        }
    }

    private fun parseSignatureCipher(cipher: String): Map<String, String> {
        val result = mutableMapOf<String, String>()
        val decoded = java.net.URLDecoder.decode(cipher, "UTF-8")
        val sIdx = decoded.indexOf("s=")
        if (sIdx >= 0) {
            val sEnd = decoded.indexOf("&", sIdx)
            result["s"] = if (sEnd > sIdx) decoded.substring(sIdx + 2, sEnd) else decoded.substring(sIdx + 2)
        }
        val spIdx = decoded.indexOf("sp=")
        if (spIdx >= 0) {
            val spEnd = decoded.indexOf("&", spIdx)
            result["sp"] = if (spEnd > spIdx) decoded.substring(spIdx + 3, spEnd) else decoded.substring(spIdx + 3)
        }
        val urlIdx = decoded.indexOf("url=")
        if (urlIdx >= 0) {
            result["url"] = decoded.substring(urlIdx + 4)
        }
        return result
    }

    private fun fetchJs(url: String): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        return try {
            conn.connectTimeout = 10000
            conn.readTimeout = 10000
            conn.inputStream.bufferedReader().readText()
        } finally {
            conn.disconnect()
        }
    }

    private fun parseDecipherFunction(js: String): (String) -> String {
        val funcBody = extractDecipherFunctionBody(js)
        val operations = parseOperations(funcBody)
        return { s: String ->
            var result = s
            for (op in operations) {
                result = op(result)
            }
            result
        }
    }

    private fun extractDecipherFunctionBody(js: String): String {
        val pattern = Pattern.compile("(?:var\\s+|\\s*=)(\\w+)\\s*=\\s*function\\(\\s*a\\s*\\)\\s*\\{\\s*a\\s*=\\s*a\\.split\\(\"\"\\)")
        val matcher = pattern.matcher(js)
        if (!matcher.find()) throw IllegalArgumentException("Cannot find decipher function")

        val funcName = matcher.group(1)
        val funcPattern = Pattern.compile(
            "(?:var\\s+)?${Pattern.quote(funcName)}\\s*=\\s*function\\(\\s*a\\s*\\)\\s*\\{[^}]+\\}",
            Pattern.DOTALL
        )
        val funcMatcher = funcPattern.matcher(js)
        if (!funcMatcher.find()) throw IllegalArgumentException("Cannot find decipher function body")
        return funcMatcher.group(0)
    }

    private fun parseOperations(funcBody: String): List<(String) -> String> {
        val operations = mutableListOf<(String) -> String>()
        val mainPattern = Pattern.compile("\\{(.*?)\\}", Pattern.DOTALL)
        val mainMatcher = mainPattern.matcher(funcBody)
        if (!mainMatcher.find()) return operations

        val body = mainMatcher.group(1)
        val callPattern = Pattern.compile("([\\w]+)\\.([\\w]+)\\(a,(\\d+)\\)")
        val callMatcher = callPattern.matcher(body)

        while (callMatcher.find()) {
            val methodName = callMatcher.group(2)
            val arg = callMatcher.group(3)?.toIntOrNull() ?: 0

            when (methodName) {
                "reverse" -> operations.add { s -> s.reversed() }
                "splice" -> operations.add { s -> s.substring(arg) }
                else -> {
                    val swapPattern = Pattern.compile(
                        "var\\s+${Pattern.quote(callMatcher.group(1))}\\s*=\\s*\\{(.*?)\\}",
                        Pattern.DOTALL
                    )
                    val swapMatcher = swapPattern.matcher(js)
                    if (swapMatcher.find()) {
                        val swapBody = swapMatcher.group(1)
                        operations.add { s -> swapChars(s, arg, swapBody) }
                    }
                }
            }
        }

        if (operations.isEmpty()) {
            val simplePattern = Pattern.compile("\\.([a-zA-Z0-9$]+)\\(a,\\s*(\\d+)\\)")
            val simpleMatcher = simplePattern.matcher(funcBody)
            while (simpleMatcher.find()) {
                val method = simpleMatcher.group(1)
                val arg = simpleMatcher.group(2)?.toIntOrNull() ?: 0
                when (method) {
                    "reverse" -> operations.add { s -> s.reversed() }
                    "splice" -> operations.add { s -> s.substring(arg) }
                    else -> operations.add { s -> swapChars(s, arg, "") }
                }
            }
        }

        return operations
    }

    private fun swapChars(s: String, n: Int, swapBody: String): String {
        val chars = s.toCharArray()
        val idx = n % chars.size
        if (idx in chars.indices && chars.size > 1) {
            val temp = chars[0]
            chars[0] = chars[idx]
            chars[idx] = temp
        }
        return String(chars)
    }

    private val js: String
        get() = throw IllegalStateException("Not initialized")
}
