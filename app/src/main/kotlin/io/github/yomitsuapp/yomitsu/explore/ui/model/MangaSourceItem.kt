package io.github.yomitsuapp.yomitsu.explore.ui.model

import io.github.yomitsuapp.yomitsu.core.model.MangaSourceInfo
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.parsers.util.longHashCode

data class MangaSourceItem(
	val source: MangaSourceInfo,
	val isGrid: Boolean,
	/** Among the most-used sources for this user's language - see SourceRanker.trendingSources. */
	val isTrending: Boolean = false,
) : ListModel {

	val id: Long = source.name.longHashCode()

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is MangaSourceItem && other.source == source
	}
}
