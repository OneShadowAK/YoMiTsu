package io.github.yomitsuapp.yomitsu.settings.sources.catalog

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.parsers.model.ParserMangaSource

sealed interface SourceCatalogItem : ListModel {

	data class Source(
		val source: ParserMangaSource,
		val isInPreset: Boolean = false,
		/** Really popular: flame-marked and listed first - see SourceRank.hotSources. */
		val isHot: Boolean = false,
	) : SourceCatalogItem {

		override fun areItemsTheSame(other: ListModel): Boolean {
			return other is Source && other.source == source
		}
	}

	data class Hint(
		@DrawableRes val icon: Int,
		@StringRes val title: Int,
		@StringRes val text: Int,
		@StringRes val actionResId: Int = 0,
	) : SourceCatalogItem {

		override fun areItemsTheSame(other: ListModel): Boolean {
			return other is Hint && other.title == title && other.actionResId == actionResId
		}
	}
}
