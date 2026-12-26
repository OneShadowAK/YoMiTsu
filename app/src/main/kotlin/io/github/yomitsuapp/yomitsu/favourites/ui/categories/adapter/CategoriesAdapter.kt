package io.github.yomitsuapp.yomitsu.favourites.ui.categories.adapter

import io.github.yomitsuapp.yomitsu.core.ui.ReorderableListAdapter
import io.github.yomitsuapp.yomitsu.favourites.ui.categories.FavouriteCategoriesListListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListStateHolderListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.emptyStateListAD
import io.github.yomitsuapp.yomitsu.list.ui.adapter.loadingStateAD
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

class CategoriesAdapter(
	onItemClickListener: FavouriteCategoriesListListener,
	listListener: ListStateHolderListener,
) : ReorderableListAdapter<ListModel>() {

	init {
		addDelegate(ListItemType.CATEGORY_LARGE, categoryAD(onItemClickListener))
		addDelegate(ListItemType.NAV_ITEM, allCategoriesAD(onItemClickListener))
		addDelegate(ListItemType.STATE_EMPTY, emptyStateListAD(listListener))
		addDelegate(ListItemType.STATE_LOADING, loadingStateAD())
	}
}
