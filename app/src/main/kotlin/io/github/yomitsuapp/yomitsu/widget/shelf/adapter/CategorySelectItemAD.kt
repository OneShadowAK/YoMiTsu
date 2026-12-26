package io.github.yomitsuapp.yomitsu.widget.shelf.adapter

import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.databinding.ItemCategoryCheckableSingleBinding
import io.github.yomitsuapp.yomitsu.widget.shelf.model.CategoryItem

fun categorySelectItemAD(
	clickListener: OnListItemClickListener<CategoryItem>
) = adapterDelegateViewBinding<CategoryItem, CategoryItem, ItemCategoryCheckableSingleBinding>(
	{ inflater, parent -> ItemCategoryCheckableSingleBinding.inflate(inflater, parent, false) },
) {

	itemView.setOnClickListener {
		clickListener.onItemClick(item, it)
	}

	bind {
		with(binding.checkedTextView) {
			text = item.name ?: getString(R.string.all_favourites)
			isChecked = item.isSelected
		}
	}
}
