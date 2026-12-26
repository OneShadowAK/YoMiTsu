package io.github.yomitsuapp.yomitsu.tracker.data

import io.github.yomitsuapp.yomitsu.core.db.entity.toManga
import io.github.yomitsuapp.yomitsu.core.db.entity.toMangaTags
import io.github.yomitsuapp.yomitsu.tracker.domain.model.TrackingLogItem
import java.time.Instant

fun TrackLogWithManga.toTrackingLogItem(): TrackingLogItem {
	val chaptersList = trackLog.chapters.split('\n').filterNot { x -> x.isEmpty() }
	return TrackingLogItem(
		id = trackLog.id,
		chapters = chaptersList,
		manga = manga.toManga(tags.toMangaTags(), null),
		createdAt = Instant.ofEpochMilli(trackLog.createdAt),
		isNew = trackLog.isUnread,
	)
}
