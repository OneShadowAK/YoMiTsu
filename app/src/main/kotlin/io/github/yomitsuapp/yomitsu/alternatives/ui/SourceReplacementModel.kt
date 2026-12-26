package io.github.yomitsuapp.yomitsu.alternatives.ui

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.parsers.model.MangaSource

data class SourceReplacementModel(
	val source: MangaSource?,
	val matched: Int,
	val total: Int,
	val matchPercent: Int,
	val isSelected: Boolean,
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is SourceReplacementModel && other.source?.name == source?.name
	}
}
