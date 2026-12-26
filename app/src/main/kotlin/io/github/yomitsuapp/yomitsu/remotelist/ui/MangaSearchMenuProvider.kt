package io.github.yomitsuapp.yomitsu.remotelist.ui

import android.view.Menu
import android.view.MenuInflater
import android.view.MenuItem
import androidx.appcompat.widget.SearchView
import androidx.core.view.MenuProvider
import androidx.core.view.inputmethod.EditorInfoCompat
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.ui.util.ReversibleAction
import io.github.yomitsuapp.yomitsu.core.util.ext.call
import io.github.yomitsuapp.yomitsu.filter.ui.FilterCoordinator
import io.github.yomitsuapp.yomitsu.list.ui.MangaListViewModel
import io.github.yomitsuapp.parsers.model.MangaListFilter

class MangaSearchMenuProvider(
	private val filter: FilterCoordinator,
	private val viewModel: MangaListViewModel,
	private val onSearchModeChanged: (Boolean) -> Unit,
) : MenuProvider, MenuItem.OnActionExpandListener, SearchView.OnQueryTextListener {

	override fun onCreateMenu(menu: Menu, menuInflater: MenuInflater) {
		menuInflater.inflate(R.menu.opt_search, menu)
		val menuItem = menu.findItem(R.id.action_search)
		menuItem.setOnActionExpandListener(this)
		val searchView = menuItem.actionView as SearchView
		searchView.setOnQueryTextListener(this)
		searchView.queryHint = menuItem.title
	}

	override fun onPrepareMenu(menu: Menu) {
		super.onPrepareMenu(menu)
		menu.findItem(R.id.action_search)?.isVisible = filter.capabilities.isSearchSupported
	}

	override fun onMenuItemSelected(menuItem: MenuItem): Boolean = false

	override fun onQueryTextSubmit(query: String?): Boolean {
		val snapshot = filter.snapshot()
		if (!query.isNullOrEmpty() && !filter.capabilities.isSearchWithFiltersSupported && snapshot.listFilter.hasNonSearchOptions()) {
			filter.set(MangaListFilter(query = query))
			viewModel.onActionDone.call(
				ReversibleAction(R.string.filter_search_warning) { filter.set(snapshot.listFilter) },
			)
		} else {
			filter.setQuery(query)
		}
		return true
	}

	override fun onQueryTextChange(newText: String?): Boolean = false

	override fun onMenuItemActionExpand(item: MenuItem): Boolean {
		(item.actionView as? SearchView)?.run {
			post { adjustSearchView() }
		}
		onSearchModeChanged(true)
		return true
	}

	override fun onMenuItemActionCollapse(item: MenuItem): Boolean {
		onSearchModeChanged(false)
		return true
	}

	private fun SearchView.adjustSearchView() {
		imeOptions = if (viewModel.isIncognitoModeEnabled) {
			imeOptions or EditorInfoCompat.IME_FLAG_NO_PERSONALIZED_LEARNING
		} else {
			imeOptions and EditorInfoCompat.IME_FLAG_NO_PERSONALIZED_LEARNING.inv()
		}
		setQuery(filter.query.value, false)
	}
}
