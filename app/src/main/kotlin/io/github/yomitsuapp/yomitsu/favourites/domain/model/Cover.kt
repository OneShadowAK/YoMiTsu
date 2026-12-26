package io.github.yomitsuapp.yomitsu.favourites.domain.model

import io.github.yomitsuapp.yomitsu.core.model.MangaSource

data class Cover(
	val url: String?,
	val source: String,
) {
	val mangaSource by lazy { MangaSource(source) }
}
