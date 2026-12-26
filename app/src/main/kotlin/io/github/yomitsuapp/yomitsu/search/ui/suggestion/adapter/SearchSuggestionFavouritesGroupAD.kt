package io.github.yomitsuapp.yomitsu.search.ui.suggestion.adapter

import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.databinding.ItemSearchSuggestionSourceTipBinding
import io.github.yomitsuapp.yomitsu.search.ui.suggestion.SearchSuggestionListener
import io.github.yomitsuapp.yomitsu.search.ui.suggestion.model.SearchSuggestionItem

/**
 * "Favourites" as one entry. The subtitle previews the list names so it is obvious what tapping it
 * will open, without needing a count nobody can interpret.
 */
fun searchSuggestionFavouritesGroupAD(
	listener: SearchSuggestionListener,
) = adapterDelegateViewBinding<SearchSuggestionItem.FavouritesGroup, SearchSuggestionItem, ItemSearchSuggestionSourceTipBinding>(
	{ inflater, parent -> ItemSearchSuggestionSourceTipBinding.inflate(inflater, parent, false) },
) {

	binding.root.setOnClickListener {
		listener.onFavouritesGroupClick()
	}

	bind {
		binding.textViewTitle.setText(R.string.favourites)
		binding.textViewSubtitle.text = item.preview
		binding.imageViewCover.setImageAsync(R.drawable.ic_heart_outline)
	}
}
