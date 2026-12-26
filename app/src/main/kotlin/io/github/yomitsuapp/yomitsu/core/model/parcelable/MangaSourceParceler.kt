package io.github.yomitsuapp.yomitsu.core.model.parcelable

import android.os.Parcel
import kotlinx.parcelize.Parceler
import io.github.yomitsuapp.yomitsu.core.model.MangaSource
import io.github.yomitsuapp.parsers.model.MangaSource

class MangaSourceParceler : Parceler<MangaSource> {

	override fun create(parcel: Parcel): MangaSource = MangaSource(parcel.readString())

	override fun MangaSource.write(parcel: Parcel, flags: Int) {
		parcel.writeString(name)
	}
}
