package io.github.yomitsuapp.yomitsu.core.ui.model

import io.github.yomitsuapp.parsers.model.ContentRating

data class MangaOverride(
	val coverUrl: String?,
	val title: String?,
	val contentRating: ContentRating?,
)
