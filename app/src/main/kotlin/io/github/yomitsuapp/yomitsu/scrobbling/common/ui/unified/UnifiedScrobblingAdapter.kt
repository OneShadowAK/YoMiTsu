package io.github.yomitsuapp.yomitsu.scrobbling.common.ui.unified

import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.adapter.emptyStateListAD
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

class UnifiedScrobblingAdapter(
	clickListener: OnListItemClickListener<UnifiedScrobblingItem>,
) : BaseListAdapter<ListModel>() {

	init {
		addDelegate(ListItemType.STATE_EMPTY, emptyStateListAD(null))
		addDelegate(ListItemType.MANGA_SCROBBLING, unifiedScrobblingAD(clickListener))
	}
}
