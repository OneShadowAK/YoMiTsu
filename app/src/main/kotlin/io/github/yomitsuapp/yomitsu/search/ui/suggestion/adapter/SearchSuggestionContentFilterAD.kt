package io.github.yomitsuapp.yomitsu.search.ui.suggestion.adapter

import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.core.ui.widgets.ChipsView
import io.github.yomitsuapp.yomitsu.databinding.ItemSearchSuggestionTagsBinding
import io.github.yomitsuapp.yomitsu.search.domain.SearchContentFilter
import io.github.yomitsuapp.yomitsu.search.ui.suggestion.SearchSuggestionListener
import io.github.yomitsuapp.yomitsu.search.ui.suggestion.model.SearchSuggestionItem

fun searchSuggestionContentFilterAD(
	listener: SearchSuggestionListener,
) = adapterDelegateViewBinding<SearchSuggestionItem.ContentFilter, SearchSuggestionItem, ItemSearchSuggestionTagsBinding>(
	{ layoutInflater, parent -> ItemSearchSuggestionTagsBinding.inflate(layoutInflater, parent, false) },
) {

	binding.chipsGenres.onChipClickListener = ChipsView.OnChipClickListener { _, data ->
		listener.onContentFilterChanged(data as? SearchContentFilter ?: return@OnChipClickListener)
	}

	bind {
		binding.chipsGenres.setChips(item.chips)
	}
}
