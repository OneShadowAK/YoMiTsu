package io.github.yomitsuapp.yomitsu.list.ui.adapter

import android.view.View
import io.github.yomitsuapp.yomitsu.list.ui.model.ListHeader

interface ListHeaderClickListener {

	fun onListHeaderClick(item: ListHeader, view: View)
}
