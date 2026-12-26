package io.github.yomitsuapp.yomitsu.history.data

import dagger.Reusable
import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.db.entity.toManga
import io.github.yomitsuapp.yomitsu.core.db.entity.toMangaTags
import io.github.yomitsuapp.yomitsu.history.domain.model.MangaWithHistory
import io.github.yomitsuapp.yomitsu.list.domain.ListFilterOption
import io.github.yomitsuapp.yomitsu.list.domain.ListSortOrder
import io.github.yomitsuapp.yomitsu.local.data.index.LocalMangaIndex
import io.github.yomitsuapp.yomitsu.local.domain.LocalObserveMapper
import io.github.yomitsuapp.parsers.model.Manga
import javax.inject.Inject

@Reusable
class HistoryLocalObserver @Inject constructor(
	localMangaIndex: LocalMangaIndex,
	private val db: MangaDatabase,
) : LocalObserveMapper<HistoryWithManga, MangaWithHistory>(localMangaIndex) {

	fun observeAll(
		order: ListSortOrder,
		filterOptions: Set<ListFilterOption>,
		limit: Int
	) = db.getHistoryDao().observeAll(order, filterOptions, limit).mapToLocal()

	override fun toManga(e: HistoryWithManga) = e.manga.toManga(e.tags.toMangaTags(), null)

	override fun toResult(e: HistoryWithManga, manga: Manga) = MangaWithHistory(
		manga = manga,
		history = e.history.toMangaHistory(),
	)
}
