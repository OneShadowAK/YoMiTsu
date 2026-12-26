package io.github.yomitsuapp.yomitsu.list.ui.adapter

import android.view.View
import io.github.yomitsuapp.yomitsu.core.ui.widgets.TipView

interface MangaListListener : MangaDetailsClickListener, ListStateHolderListener, ListHeaderClickListener,
	TipView.OnButtonClickListener, QuickFilterClickListener {

	fun onFilterClick(view: View?)
}
