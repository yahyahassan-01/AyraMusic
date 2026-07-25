package me.ayra.music.ytm

import android.os.Parcel
import android.os.Parcelable

data class AudioMetadata(
    val title: String? = null,
    val artist: String? = null,
    val album: String? = null,
    val albumArtist: String? = null,
    val track: Int? = null,
    val disc: Int? = null,
    val year: Int? = null,
    val genre: String? = null,
    val comment: String? = null,
    val composer: String? = null,
) : Parcelable {
    constructor(parcel: Parcel) : this(
        title = parcel.readString(),
        artist = parcel.readString(),
        album = parcel.readString(),
        albumArtist = parcel.readString(),
        track = parcel.readValue(Int::class.java?.classLoader) as? Int,
        disc = parcel.readValue(Int::class.java?.classLoader) as? Int,
        year = parcel.readValue(Int::class.java?.classLoader) as? Int,
        genre = parcel.readString(),
        comment = parcel.readString(),
        composer = parcel.readString(),
    )

    override fun writeToParcel(parcel: Parcel, flags: Int) {
        parcel.writeString(title)
        parcel.writeString(artist)
        parcel.writeString(album)
        parcel.writeString(albumArtist)
        parcel.writeValue(track)
        parcel.writeValue(disc)
        parcel.writeValue(year)
        parcel.writeString(genre)
        parcel.writeString(comment)
        parcel.writeString(composer)
    }

    override fun describeContents(): Int = 0

    companion object CREATOR : Parcelable.Creator<AudioMetadata> {
        override fun createFromParcel(parcel: Parcel): AudioMetadata = AudioMetadata(parcel)
        override fun newArray(size: Int): Array<AudioMetadata?> = arrayOfNulls(size)
    }
}
