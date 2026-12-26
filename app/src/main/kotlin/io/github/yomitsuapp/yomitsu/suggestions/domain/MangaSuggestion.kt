package io.github.yomitsuapp.yomitsu.suggestions.domain

import androidx.annotation.FloatRange
import io.github.yomitsuapp.parsers.model.Manga

data class MangaSuggestion(
	val manga: Manga,
	@FloatRange(from = 0.0, to = 1.0)
	val relevance: Float,
)