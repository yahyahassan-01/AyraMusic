package me.ayra.music.ytm

data class YoutubeMusicAccount(
    val name: String = "",
    val email: String = "",
    val thumbnailUrl: String? = null,
    val cookie: String = "",
    val selected: Boolean = false,
)
