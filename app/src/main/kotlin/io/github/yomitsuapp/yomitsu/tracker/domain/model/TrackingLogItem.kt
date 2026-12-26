package io.github.yomitsuapp.yomitsu.tracker.domain.model

import io.github.yomitsuapp.parsers.model.Manga
import java.time.Instant

data class TrackingLogItem(
	val id: Long,
	val manga: Manga,
	val chapters: List<String>,
	val createdAt: Instant,
	val isNew: Boolean,
)
