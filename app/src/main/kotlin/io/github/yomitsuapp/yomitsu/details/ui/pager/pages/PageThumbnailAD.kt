package io.github.yomitsuapp.yomitsu.details.ui.pager.pages

import coil3.size.Size
import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.model.isTextPageUrl
import io.github.yomitsuapp.yomitsu.core.model.isTextSource
import io.github.yomitsuapp.yomitsu.core.ui.list.AdapterDelegateClickListenerAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.core.util.ext.setTextColorAttr
import io.github.yomitsuapp.yomitsu.databinding.ItemPageThumbBinding
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import com.google.android.material.R as materialR

fun pageThumbnailAD(
	clickListener: OnListItemClickListener<PageThumbnail>,
) = adapterDelegateViewBinding<PageThumbnail, ListModel, ItemPageThumbBinding>(
	{ inflater, parent -> ItemPageThumbBinding.inflate(inflater, parent, false) },
) {

	val gridWidth = itemView.context.resources.getDimensionPixelSize(R.dimen.preferred_grid_width)
	binding.imageViewThumb.exactImageSize = Size(
		width = gridWidth,
		height = (gridWidth / 13f * 18f).toInt(),
	)

	AdapterDelegateClickListenerAdapter(this, clickListener).attach(itemView)

	bind {
		// A page of a novel source carries a web address, so its source says what it is; no getPageUrl for that
		if (item.page.source.isTextSource() || isTextPageUrl(item.page.url)) {
			// A book chapter has no picture; a plain tile, not the error image the image loader would end up with
			binding.imageViewThumb.disposeImage()
			binding.imageViewThumb.setImageResource(R.drawable.ic_text_page_placeholder)
		} else {
			binding.imageViewThumb.setImageAsync(item.page)
		}
		with(binding.textViewNumber) {
			setBackgroundResource(if (item.isCurrent) R.drawable.bg_badge_accent else R.drawable.bg_badge_empty)
			setTextColorAttr(if (item.isCurrent) materialR.attr.colorOnTertiary else android.R.attr.textColorPrimary)
			text = item.number.toString()
		}
	}
}
