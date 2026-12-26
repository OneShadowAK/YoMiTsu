package io.github.yomitsuapp.yomitsu.settings.sources.catalog

import android.content.Context
import io.github.yomitsuapp.yomitsu.core.model.getTitle
import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.core.ui.list.fastscroll.FastScroller
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.adapter.loadingStateAD
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

class SourcesCatalogAdapter(
	listener: OnListItemClickListener<SourceCatalogItem.Source>,
	onHintActionClick: () -> Unit,
) : BaseListAdapter<ListModel>(), FastScroller.SectionIndexer {

	init {
		addDelegate(ListItemType.CHAPTER_LIST, sourceCatalogItemSourceAD(listener))
		addDelegate(ListItemType.HINT_EMPTY, sourceCatalogItemHintAD(onHintActionClick))
		addDelegate(ListItemType.STATE_LOADING, loadingStateAD())
	}

	override fun getSectionText(context: Context, position: Int): CharSequence? {
		return (items.getOrNull(position) as? SourceCatalogItem.Source)?.source?.getTitle(context)?.take(1)
	}
}
