package io.github.yomitsuapp.yomitsu.favourites.ui.container

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

data class FavouriteTabModel(
	val id: Long,
	val title: String?,
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is FavouriteTabModel && other.id == id
	}
}
