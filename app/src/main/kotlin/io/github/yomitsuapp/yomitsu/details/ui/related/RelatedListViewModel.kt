package io.github.yomitsuapp.yomitsu.details.ui.related

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.plus
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.model.parcelable.ParcelableManga
import io.github.yomitsuapp.yomitsu.core.nav.AppRouter
import io.github.yomitsuapp.yomitsu.core.parser.MangaDataRepository
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.details.domain.RelatedMangaUseCase
import io.github.yomitsuapp.yomitsu.core.util.ext.call
import io.github.yomitsuapp.yomitsu.core.util.ext.printStackTraceDebug
import io.github.yomitsuapp.yomitsu.core.util.ext.require
import io.github.yomitsuapp.yomitsu.list.domain.MangaListMapper
import io.github.yomitsuapp.yomitsu.list.ui.MangaListViewModel
import io.github.yomitsuapp.yomitsu.list.ui.model.EmptyState
import io.github.yomitsuapp.yomitsu.list.ui.model.LoadingState
import io.github.yomitsuapp.yomitsu.list.ui.model.toErrorState
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageChanges
import io.github.yomitsuapp.yomitsu.local.domain.model.LocalManga
import io.github.yomitsuapp.parsers.model.Manga
import javax.inject.Inject

@HiltViewModel
class RelatedListViewModel @Inject constructor(
	savedStateHandle: SavedStateHandle,
	settings: AppSettings,
	private val relatedMangaUseCase: RelatedMangaUseCase,
	private val mangaListMapper: MangaListMapper,
	mangaDataRepository: MangaDataRepository,
	@LocalStorageChanges localStorageChanges: SharedFlow<LocalManga?>,
) : MangaListViewModel(settings, mangaDataRepository, localStorageChanges) {

	private val seed = savedStateHandle.require<ParcelableManga>(AppRouter.KEY_MANGA).manga
	private val mangaList = MutableStateFlow<List<Manga>?>(null)
	private val listError = MutableStateFlow<Throwable?>(null)
	private var loadingJob: Job? = null

	override val content = combine(
		mangaList,
		observeListModeWithTriggers(),
		listError,
	) { list, mode, error ->
		when {
			list.isNullOrEmpty() && error != null -> listOf(error.toErrorState(canRetry = true))
			list == null -> listOf(LoadingState())
			list.isEmpty() -> listOf(createEmptyState())
			else -> mangaListMapper.toListModelList(list, mode)
		}
	}.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, listOf(LoadingState()))

	init {
		loadList()
	}

	override fun onRefresh() {
		loadList()
	}

	override fun onRetry() {
		loadList()
	}

	private fun loadList(): Job {
		loadingJob?.let {
			if (it.isActive) return it
		}
		return launchLoadingJob(Dispatchers.Default) {
			try {
				listError.value = null
				// Same path as the details screen's row: the server first, the source's own related
				// list when it cannot answer.
				mangaList.value = relatedMangaUseCase(seed).orEmpty()
			} catch (e: CancellationException) {
				throw e
			} catch (e: Throwable) {
				e.printStackTraceDebug()
				listError.value = e
				if (!mangaList.value.isNullOrEmpty()) {
					errorEvent.call(e)
				}
			}
		}.also { loadingJob = it }
	}

	private fun createEmptyState() = EmptyState(
		icon = R.drawable.ic_empty_common,
		textPrimary = R.string.nothing_found,
		textSecondary = 0,
		actionStringRes = 0,
	)
}

