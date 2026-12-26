package io.github.yomitsuapp.yomitsu.history.ui

import android.os.Bundle
import android.view.Menu
import android.view.MenuInflater
import android.view.MenuItem
import androidx.appcompat.view.ActionMode
import androidx.core.view.isVisible
import androidx.fragment.app.viewModels
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.launch
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.nav.router
import io.github.yomitsuapp.yomitsu.core.ui.dialog.buildAlertDialog
import io.github.yomitsuapp.yomitsu.core.ui.list.ListSelectionController
import io.github.yomitsuapp.yomitsu.core.ui.list.RecyclerScrollKeeper
import io.github.yomitsuapp.yomitsu.core.ui.util.MenuInvalidator
import io.github.yomitsuapp.yomitsu.core.util.ext.addMenuProvider
import io.github.yomitsuapp.yomitsu.core.util.ext.observe
import io.github.yomitsuapp.yomitsu.core.util.ext.viewLifecycleScope
import io.github.yomitsuapp.yomitsu.databinding.FragmentListBinding
import io.github.yomitsuapp.yomitsu.list.domain.ListFilterOption
import io.github.yomitsuapp.yomitsu.list.ui.MangaListFragment
import io.github.yomitsuapp.yomitsu.list.ui.showGenresFilterDialog
import io.github.yomitsuapp.yomitsu.list.ui.size.DynamicItemSizeResolver

@AndroidEntryPoint
class HistoryListFragment : MangaListFragment() {

	override val viewModel by viewModels<HistoryListViewModel>()
	override val isSwipeRefreshEnabled = false

	override fun onViewBindingCreated(binding: FragmentListBinding, savedInstanceState: Bundle?) {
		super.onViewBindingCreated(binding, savedInstanceState)
		RecyclerScrollKeeper(binding.recyclerView).attach()
		addMenuProvider(HistoryListMenuProvider(binding.root.context, router, viewModel))
		binding.mediaPanelSwitcher.isVisible = true
		binding.mediaPanelSwitcher.onDomainSelected = viewModel::selectDomain
		viewModel.activeDomain.observe(viewLifecycleOwner, binding.mediaPanelSwitcher::setSelectedDomain)
		viewModel.isStatsEnabled.observe(viewLifecycleOwner, MenuInvalidator(requireActivity()))
	}

	override fun onScrolledToEnd() = viewModel.requestMoreItems()

	override fun onEmptyActionClick() = viewModel.clearFilter()

	override fun onFilterOptionClick(option: ListFilterOption) {
		if (option == ListFilterOption.Genres) {
			viewLifecycleScope.launch {
				val ctx = context ?: return@launch
				val genres = viewModel.getAvailableGenres()
				showGenresFilterDialog(
					context = ctx,
					genres = genres,
					selected = viewModel.getSelectedGenres(),
					onApply = viewModel::setSelectedGenres,
				)
			}
		} else {
			super.onFilterOptionClick(option)
		}
	}

	override fun onCreateActionMode(
		controller: ListSelectionController,
		menuInflater: MenuInflater,
		menu: Menu
	): Boolean {
		menuInflater.inflate(R.menu.mode_history, menu)
		return super.onCreateActionMode(controller, menuInflater, menu)
	}

	override fun onActionItemClicked(controller: ListSelectionController, mode: ActionMode?, item: MenuItem): Boolean {
		return when (item.itemId) {
			R.id.action_remove -> {
				viewModel.removeFromHistory(selectedItemsIds)
				mode?.finish()
				true
			}

			R.id.action_mark_current -> {
				val itemsSnapshot = selectedItems
				buildAlertDialog(context ?: return false, isCentered = true) {
					setTitle(item.title)
					setIcon(item.icon)
					setMessage(R.string.mark_as_completed_prompt)
					setNegativeButton(android.R.string.cancel, null)
					setPositiveButton(android.R.string.ok) { _, _ ->
						viewModel.markAsRead(itemsSnapshot)
						mode?.finish()
					}
				}.show()
				true
			}

			else -> super.onActionItemClicked(controller, mode, item)
		}
	}

	override fun onCreateAdapter() = HistoryListAdapter(
		this,
		DynamicItemSizeResolver(resources, viewLifecycleOwner, settings, adjustWidth = false),
	)
}
