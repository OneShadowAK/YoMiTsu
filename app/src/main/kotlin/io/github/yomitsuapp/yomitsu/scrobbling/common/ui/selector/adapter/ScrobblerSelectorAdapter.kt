package io.github.yomitsuapp.yomitsu.scrobbling.common.ui.selector.adapter

import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListStateHolderListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.loadingFooterAD
import io.github.yomitsuapp.yomitsu.list.ui.adapter.loadingStateAD
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerManga

class ScrobblerSelectorAdapter(
	clickListener: OnListItemClickListener<ScrobblerManga>,
	stateHolderListener: ListStateHolderListener,
) : BaseListAdapter<ListModel>() {

	init {
		addDelegate(ListItemType.STATE_LOADING, loadingStateAD())
		addDelegate(ListItemType.MANGA_SCROBBLING, scrobblingMangaAD(clickListener))
		addDelegate(ListItemType.FOOTER_LOADING, loadingFooterAD())
		addDelegate(ListItemType.HINT_EMPTY, scrobblerHintAD(stateHolderListener))
	}
}
