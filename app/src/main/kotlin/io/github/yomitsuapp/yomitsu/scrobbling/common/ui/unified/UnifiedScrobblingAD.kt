package io.github.yomitsuapp.yomitsu.scrobbling.common.ui.unified

import android.content.res.ColorStateList
import android.widget.ImageView
import android.widget.LinearLayout
import androidx.core.view.isVisible
import androidx.core.widget.ImageViewCompat
import com.google.android.material.color.MaterialColors
import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.ui.list.AdapterDelegateClickListenerAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.databinding.ItemUnifiedScrobblingBinding
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import com.google.android.material.R as materialR

fun unifiedScrobblingAD(
	clickListener: OnListItemClickListener<UnifiedScrobblingItem>,
) = adapterDelegateViewBinding<UnifiedScrobblingItem, ListModel, ItemUnifiedScrobblingBinding>(
	{ layoutInflater, parent -> ItemUnifiedScrobblingBinding.inflate(layoutInflater, parent, false) },
) {

	AdapterDelegateClickListenerAdapter(this, clickListener).attach(itemView)
	val statusStrings = context.resources.getStringArray(R.array.scrobbling_statuses)
	val iconSize = (16 * context.resources.displayMetrics.density).toInt()
	val iconSpacing = (4 * context.resources.displayMetrics.density).toInt()
	val iconTint = ColorStateList.valueOf(
		MaterialColors.getColor(itemView, materialR.attr.colorOnSurfaceVariant),
	)

	bind {
		binding.imageViewCover.setImageAsync(item.coverUrl, item.source)
		binding.textViewTitle.text = item.title

		val statusText = item.status?.let { statusStrings.getOrNull(it.ordinal) }
		binding.textViewStatus.text = statusText
		binding.textViewStatus.isVisible = !statusText.isNullOrEmpty()

		binding.ratingBar.isVisible = item.rating > 0f
		binding.ratingBar.rating = item.rating * binding.ratingBar.numStars

		binding.layoutServices.removeAllViews()
		item.services.forEachIndexed { index, service ->
			val icon = ImageView(context).apply {
				setImageResource(service.iconResId)
				contentDescription = context.getString(service.titleResId)
				scaleType = ImageView.ScaleType.FIT_CENTER
				ImageViewCompat.setImageTintList(this, iconTint)
				layoutParams = LinearLayout.LayoutParams(iconSize, iconSize).apply {
					if (index > 0) {
						marginStart = iconSpacing
					}
				}
			}
			binding.layoutServices.addView(icon)
		}
	}
}
