package io.github.yomitsuapp.yomitsu.history.domain.model

import io.github.yomitsuapp.yomitsu.core.model.MangaHistory
import io.github.yomitsuapp.parsers.model.Manga

data class MangaWithHistory(
	val manga: Manga,
	val history: MangaHistory
)
