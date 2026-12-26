package io.github.yomitsuapp.yomitsu.list.ui.size

import android.view.View
import android.widget.TextView
import io.github.yomitsuapp.yomitsu.history.ui.util.ReadingProgressView

interface ItemSizeResolver {

	val cellWidth: Int

	fun attachToView(
		view: View,
		textView: TextView?,
		progressView: ReadingProgressView?,
	)
}
