package io.github.yomitsuapp.yomitsu.tracker.data

import androidx.room.Embedded
import androidx.room.Relation
import io.github.yomitsuapp.yomitsu.core.db.entity.MangaEntity

class TrackWithManga(
	@Embedded val track: TrackEntity,
	@Relation(
		parentColumn = "manga_id",
		entityColumn = "manga_id",
	)
	val manga: MangaEntity,
)
