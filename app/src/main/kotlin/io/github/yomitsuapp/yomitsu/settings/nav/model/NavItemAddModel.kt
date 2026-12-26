package io.github.yomitsuapp.yomitsu.settings.nav.model

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

data class NavItemAddModel(
	val canAdd: Boolean,
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean = other is NavItemAddModel
}
