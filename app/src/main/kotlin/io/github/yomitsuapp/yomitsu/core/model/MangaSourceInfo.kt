package io.github.yomitsuapp.yomitsu.core.model

import io.github.yomitsuapp.parsers.model.MangaSource

data class MangaSourceInfo(
	val mangaSource: MangaSource,
	val isEnabled: Boolean,
	val isPinned: Boolean,
) : MangaSource by mangaSource
