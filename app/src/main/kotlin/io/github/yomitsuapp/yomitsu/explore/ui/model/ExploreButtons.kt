package io.github.yomitsuapp.yomitsu.explore.ui.model

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

data class ExploreButtons(
	val isRandomLoading: Boolean,
	val activePresetName: String? = null,
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is ExploreButtons
	}
}
