package io.github.yomitsuapp.yomitsu.search.ui.suggestion

import android.text.TextWatcher
import android.widget.TextView
import io.github.yomitsuapp.yomitsu.core.model.FavouriteCategory
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.model.MangaSource
import io.github.yomitsuapp.parsers.model.MangaTag
import io.github.yomitsuapp.yomitsu.search.domain.SearchContentFilter
import io.github.yomitsuapp.yomitsu.search.domain.SearchKind

interface SearchSuggestionListener : TextWatcher, TextView.OnEditorActionListener {

	fun onMangaClick(manga: Manga)

	fun onQueryClick(query: String, kind: SearchKind, submit: Boolean)

	fun onSourceToggle(source: MangaSource, isEnabled: Boolean)

	fun onSourceClick(source: MangaSource)

	fun onTagClick(tag: MangaTag)

	fun onScopeChanged(isScoped: Boolean)

	fun onContentFilterChanged(filter: SearchContentFilter)

	fun onFavouriteCategoryClick(category: FavouriteCategory)

	/** Expands the single "favourites" entry into every list. */
	fun onFavouritesGroupClick()
}
