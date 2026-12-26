package io.github.yomitsuapp.yomitsu.explore.ui.model

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

data class ExploreWrapBanner(
	val year: Int,
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is ExploreWrapBanner
	}
}
