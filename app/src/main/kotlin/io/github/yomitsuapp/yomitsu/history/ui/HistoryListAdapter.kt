package io.github.yomitsuapp.yomitsu.history.ui

import android.content.Context
import io.github.yomitsuapp.yomitsu.core.ui.list.fastscroll.FastScroller
import io.github.yomitsuapp.yomitsu.list.ui.adapter.MangaListAdapter
import io.github.yomitsuapp.yomitsu.list.ui.adapter.MangaListListener
import io.github.yomitsuapp.yomitsu.list.ui.size.ItemSizeResolver

class HistoryListAdapter(
	listener: MangaListListener,
	sizeResolver: ItemSizeResolver,
) : MangaListAdapter(listener, sizeResolver), FastScroller.SectionIndexer {

	override fun getSectionText(context: Context, position: Int): CharSequence? {
		return findHeader(position)?.getText(context)
	}
}
