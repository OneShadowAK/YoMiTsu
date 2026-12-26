package io.github.yomitsuapp.yomitsu.suggestions.ui

import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.plus
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.parser.MangaDataRepository
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.core.prefs.observeAsFlow
import io.github.yomitsuapp.yomitsu.core.util.ext.onFirst
import io.github.yomitsuapp.yomitsu.discover.data.DiscoverDismissals
import io.github.yomitsuapp.yomitsu.discover.domain.MangaDismisser
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.yomitsu.list.domain.MangaListMapper
import io.github.yomitsuapp.yomitsu.list.domain.QuickFilterListener
import io.github.yomitsuapp.yomitsu.list.ui.MangaListViewModel
import io.github.yomitsuapp.yomitsu.list.ui.model.EmptyState
import io.github.yomitsuapp.yomitsu.list.ui.model.LoadingState
import io.github.yomitsuapp.yomitsu.list.ui.model.toErrorState
import io.github.yomitsuapp.yomitsu.suggestions.data.SuggestionLog
import io.github.yomitsuapp.yomitsu.suggestions.data.SuggestionSurface
import io.github.yomitsuapp.yomitsu.suggestions.domain.SuggestionRepository
import io.github.yomitsuapp.yomitsu.suggestions.domain.SuggestionsListQuickFilter
import javax.inject.Inject
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageChanges
import io.github.yomitsuapp.yomitsu.local.domain.model.LocalManga
import kotlinx.coroutines.flow.SharedFlow

@HiltViewModel
class SuggestionsViewModel @Inject constructor(
	repository: SuggestionRepository,
	settings: AppSettings,
	private val mangaListMapper: MangaListMapper,
	private val quickFilter: SuggestionsListQuickFilter,
	private val suggestionsScheduler: SuggestionsWorker.Scheduler,
	dismissals: DiscoverDismissals,
	private val dismisser: MangaDismisser,
	private val suggestionLog: SuggestionLog,
	mangaDataRepository: MangaDataRepository,
	@LocalStorageChanges localStorageChanges: SharedFlow<LocalManga?>,
) : MangaListViewModel(settings, mangaDataRepository, localStorageChanges), QuickFilterListener by quickFilter {

	override val listMode = settings.observeAsFlow(AppSettings.KEY_LIST_MODE_SUGGESTIONS) { suggestionsListMode }
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, settings.suggestionsListMode)

	override val content = combine(
		quickFilter.appliedOptions.combineWithSettings().flatMapLatest { repository.observeAll(0, it) },
		quickFilter.appliedOptions,
		observeListModeWithTriggers(),
		dismissals.observe(),
	) { stored, filters, mode, dismissed ->
		// Also what was passed on since the worker last ran, or under another name than the one it is stored by
		val list = stored.filterNot { dismissed.matches(it) }
		when {
			list.isEmpty() -> if (filters.isEmpty()) {
				listOf(
					EmptyState(
						icon = R.drawable.ic_empty_common,
						textPrimary = R.string.nothing_found,
						textSecondary = R.string.text_suggestion_holder,
						actionStringRes = 0,
					),
				)
			} else {
				listOfNotNull(
					quickFilter.filterItem(filters),
					EmptyState(
						icon = R.drawable.ic_empty_common,
						textPrimary = R.string.nothing_found,
						textSecondary = R.string.text_empty_holder_secondary_filtered,
						actionStringRes = 0,
					),
				)
			}

			else -> buildList(list.size + 1) {
				quickFilter.filterItem(filters)?.let(::add)
				mangaListMapper.toListModelList(this, list, mode)
			}
		}
	}.onStart {
		loadingCounter.increment()
	}.onFirst {
		loadingCounter.decrement()
	}.catch {
		emit(listOf(it.toErrorState(canRetry = false)))
	}.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, listOf(LoadingState()))

	override fun onRefresh() = Unit

	override fun onRetry() = Unit

	/** @return what to pass to [undoDismiss] to take them back */
	fun dismiss(manga: Collection<Manga>): List<String> = dismisser.dismiss(manga)

	fun undoDismiss(keys: Collection<String>) = dismisser.undo(keys)

	/** The reader tapped a suggestion to open it. */
	fun onOpened(manga: Manga) {
		launchJob(Dispatchers.Default) {
			suggestionLog.logOpen(SuggestionSurface.SUGGESTIONS, manga.id, manga.title)
		}
	}

	fun updateSuggestions() {
		launchJob(Dispatchers.Default) {
			suggestionsScheduler.startNow()
		}
	}
}
