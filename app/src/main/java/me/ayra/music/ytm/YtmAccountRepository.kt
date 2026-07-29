package me.ayra.music.ytm

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

class YtmAccountRepository(context: Context) {
    private val preferences: SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun loadAccounts(): List<YoutubeMusicAccount> {
        val json = preferences.getString(KEY_ACCOUNTS, null) ?: return emptyList()
        return runCatching {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { i ->
                array.optJSONObject(i)?.toAccount()
            }
        }.getOrDefault(emptyList())
    }

    fun getSelectedAccount(): YoutubeMusicAccount? =
        loadAccounts().firstOrNull { it.selected }

    fun addAccount(account: YoutubeMusicAccount) {
        val accounts = loadAccounts().toMutableList()
        val existingIndex = accounts.indexOfFirst { it.email == account.email }
        if (existingIndex >= 0) {
            accounts[existingIndex] = account.copy(selected = true)
        } else {
            accounts.forEachIndexed { i, a -> accounts[i] = a.copy(selected = false) }
            accounts.add(account.copy(selected = true))
        }
        saveAccounts(accounts)
    }

    fun selectAccount(email: String) {
        val accounts = loadAccounts().map {
            it.copy(selected = it.email == email)
        }
        saveAccounts(accounts)
    }

    fun removeAccount(email: String) {
        val accounts = loadAccounts().filter { it.email != email }
        if (accounts.isNotEmpty() && accounts.none { it.selected }) {
            accounts.firstOrNull()?.let { first ->
                saveAccounts(accounts.map { if (it.email == first.email) it.copy(selected = true) else it })
                return
            }
        }
        saveAccounts(accounts)
    }

    fun logoutAll() {
        preferences.edit().remove(KEY_ACCOUNTS).apply()
    }

    private fun saveAccounts(accounts: List<YoutubeMusicAccount>) {
        val array = JSONArray()
        accounts.forEach { account ->
            array.put(account.toJson())
        }
        preferences.edit().putString(KEY_ACCOUNTS, array.toString()).apply()
    }

    private fun JSONObject.toAccount(): YoutubeMusicAccount =
        YoutubeMusicAccount(
            name = optString("name", ""),
            email = optString("email", ""),
            thumbnailUrl = optString("thumbnailUrl", "").ifBlank { null },
            cookie = optString("cookie", ""),
            selected = optBoolean("selected", false),
        )

    private fun YoutubeMusicAccount.toJson(): JSONObject =
        JSONObject().apply {
            put("name", name)
            put("email", email)
            put("thumbnailUrl", thumbnailUrl ?: "")
            put("cookie", cookie)
            put("selected", selected)
        }

    private companion object {
        const val PREFS_NAME = "ytm_accounts"
        const val KEY_ACCOUNTS = "accounts"
    }
}
