package io.github.yomitsuapp.yomitsu.details.ui.scrobbling

import io.github.yomitsuapp.yomitsu.core.nav.AppRouter
import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

class ScrollingInfoAdapter(
	router: AppRouter,
) : BaseListAdapter<ListModel>() {

	init {
		delegatesManager.addDelegate(scrobblingInfoAD(router))
	}
}
