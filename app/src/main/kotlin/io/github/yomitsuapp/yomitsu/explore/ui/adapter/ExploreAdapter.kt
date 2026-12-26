package io.github.yomitsuapp.yomitsu.explore.ui.adapter

import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.explore.ui.model.MangaSourceItem
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.adapter.emptyHintAD
import io.github.yomitsuapp.yomitsu.list.ui.adapter.listHeaderAD
import io.github.yomitsuapp.yomitsu.list.ui.adapter.loadingStateAD
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.parsers.model.Manga

class ExploreAdapter(
	listener: ExploreListEventListener,
	clickListener: OnListItemClickListener<MangaSourceItem>,
	mangaClickListener: OnListItemClickListener<Manga>,
) : BaseListAdapter<ListModel>() {

	init {
		addDelegate(ListItemType.EXPLORE_BUTTONS, exploreButtonsAD(listener))
		addDelegate(ListItemType.EXPLORE_WRAP, exploreWrapBannerAD(listener))
		addDelegate(
			ListItemType.EXPLORE_SUGGESTION,
			exploreRecommendationItemAD(mangaClickListener),
		)
		addDelegate(ListItemType.HEADER, listHeaderAD(listener))
		addDelegate(ListItemType.EXPLORE_SOURCE_LIST, exploreSourceListItemAD(clickListener))
		addDelegate(ListItemType.EXPLORE_SOURCE_GRID, exploreSourceGridItemAD(clickListener))
		addDelegate(ListItemType.HINT_EMPTY, emptyHintAD(listener))
		addDelegate(ListItemType.STATE_LOADING, loadingStateAD())
	}
}
