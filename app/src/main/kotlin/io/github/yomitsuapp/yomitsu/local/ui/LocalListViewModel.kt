package io.github.yomitsuapp.yomitsu.local.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.lifecycle.SavedStateHandle
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharedFlow
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.model.toChipModel
import io.github.yomitsuapp.yomitsu.core.nav.AppRouter
import io.github.yomitsuapp.yomitsu.core.parser.MangaDataRepository
import io.github.yomitsuapp.yomitsu.core.parser.MangaRepository
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.core.prefs.ListMode
import io.github.yomitsuapp.yomitsu.core.ui.widgets.ChipsView
import io.github.yomitsuapp.yomitsu.core.util.ext.MutableEventFlow
import io.github.yomitsuapp.yomitsu.core.util.ext.call
import io.github.yomitsuapp.yomitsu.core.util.ext.toFileOrNull
import io.github.yomitsuapp.yomitsu.core.util.ext.toUriOrNull
import io.github.yomitsuapp.yomitsu.explore.data.MangaSourcesRepository
import io.github.yomitsuapp.yomitsu.explore.domain.ExploreRepository
import io.github.yomitsuapp.yomitsu.filter.ui.FilterCoordinator
import io.github.yomitsuapp.yomitsu.list.domain.ListFilterOption
import io.github.yomitsuapp.yomitsu.list.domain.MangaListMapper
import io.github.yomitsuapp.yomitsu.list.domain.QuickFilterListener
import io.github.yomitsuapp.yomitsu.list.ui.model.EmptyState
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.yomitsu.list.ui.model.MangaListModel
import io.github.yomitsuapp.yomitsu.list.ui.model.QuickFilter
import io.github.yomitsuapp.yomitsu.list.ui.model.TipModel
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageChanges
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageManager
import io.github.yomitsuapp.yomitsu.local.domain.DeleteLocalMangaUseCase
import io.github.yomitsuapp.yomitsu.local.domain.model.LocalManga
import io.github.yomitsuapp.parsers.model.ContentType
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.yomitsu.remotelist.ui.RemoteListViewModel
import javax.inject.Inject

@HiltViewModel
class LocalListViewModel @Inject constructor(
	savedStateHandle: SavedStateHandle,
	mangaRepositoryFactory: MangaRepository.Factory,
	filterCoordinator: FilterCoordinator,
	private val settings: AppSettings,
	mangaListMapper: MangaListMapper,
	private val deleteLocalMangaUseCase: DeleteLocalMangaUseCase,
	exploreRepository: ExploreRepository,
	@param:LocalStorageChanges private val localStorageChanges: SharedFlow<LocalManga?>,
	private val localStorageManager: LocalStorageManager,
	sourcesRepository: MangaSourcesRepository,
	mangaDataRepository: MangaDataRepository,
	@ApplicationContext appContext: Context,
) : RemoteListViewModel(
	savedStateHandle = savedStateHandle,
	mangaRepositoryFactory = mangaRepositoryFactory,
	filterCoordinator = filterCoordinator,
	settings = settings,
	mangaListMapper = mangaListMapper,
	exploreRepository = exploreRepository,
	sourcesRepository = sourcesRepository,
	mangaDataRepository = mangaDataRepository,
	appContext = appContext,
	localStorageChanges = localStorageChanges,
), SharedPreferences.OnSharedPreferenceChangeListener, QuickFilterListener {

	val onMangaRemoved = MutableEventFlow<Unit>()
	private val showInlineFilter: Boolean = savedStateHandle[AppRouter.KEY_IS_BOTTOMTAB] ?: false

	init {
		launchJob(Dispatchers.Default) {
			localStorageChanges
				.collect {
					loadList(filterCoordinator.snapshot(), append = false).join()
				}
		}
		settings.subscribe(this)
	}

	override suspend fun onBuildList(list: MutableList<ListModel>) {
		super.onBuildList(list)
		if (showInlineFilter) {
			createFilterHeader(maxCount = 16)?.let {
				list.add(0, it)
			}
		}
		if (!localStorageManager.hasExternalStoragePermission(isReadOnly = true)) {
			for (item in list) {
				if (item !is MangaListModel) {
					continue
				}
				val file = item.manga.url.toUriOrNull()?.toFileOrNull() ?: continue
				if (localStorageManager.isOnExternalStorage(file)) {
					val tip = TipModel(
						key = "permission",
						title = R.string.external_storage,
						text = R.string.missing_storage_permission,
						icon = R.drawable.ic_storage,
						primaryButtonText = R.string.fix,
						secondaryButtonText = R.string.settings,
					)
					list.add(0, tip)
					return
				}
			}
		}
	}

	override fun setFilterOption(option: ListFilterOption, isApplied: Boolean) {
		when (option) {
			is ListFilterOption.Tag -> filterCoordinator.toggleTag(option.tag, isApplied)
			is ListFilterOption.ContentType -> selectKind(option.contentType, isApplied)
			else -> Unit
		}
	}

	override fun toggleFilterOption(option: ListFilterOption) {
		when (option) {
			is ListFilterOption.Tag -> {
				val tag = option.tag
				val isSelected = tag in filterCoordinator.snapshot().listFilter.tags
				filterCoordinator.toggleTag(option.tag, !isSelected)
			}

			is ListFilterOption.ContentType -> {
				val isSelected = option.contentType in filterCoordinator.snapshot().listFilter.types
				selectKind(option.contentType, !isSelected)
			}

			else -> Unit
		}
	}

	/** Books or comics, one at a time: asking for both would be asking for everything, which is no chip at all. */
	private fun selectKind(type: ContentType, isSelected: Boolean) {
		if (isSelected) {
			for (other in filterCoordinator.snapshot().listFilter.types) {
				if (other != type) filterCoordinator.toggleContentType(other, false)
			}
		}
		filterCoordinator.toggleContentType(type, isSelected)
	}

	override fun clearFilter() = filterCoordinator.reset()

	override fun onCleared() {
		settings.unsubscribe(this)
		super.onCleared()
	}

	override fun onSharedPreferenceChanged(sharedPreferences: SharedPreferences?, key: String?) {
		if (key == AppSettings.KEY_LOCAL_MANGA_DIRS) {
			onRefresh()
		}
	}

	fun delete(ids: Set<Long>) {
		launchLoadingJob(Dispatchers.Default) {
			deleteLocalMangaUseCase(ids)
			onMangaRemoved.call(Unit)
		}
	}

	override suspend fun mapMangaList(
		destination: MutableCollection<in ListModel>,
		manga: Collection<Manga>,
		mode: ListMode
	) = mangaListMapper.toListModelList(destination, manga, mode, MangaListMapper.NO_SAVED)

	override fun createEmptyState(canResetFilter: Boolean): EmptyState = if (canResetFilter) {
		super.createEmptyState(true)
	} else {
		EmptyState(
			icon = R.drawable.ic_empty_local,
			textPrimary = R.string.text_local_holder_primary,
			textSecondary = R.string.text_local_holder_secondary,
			actionStringRes = R.string._import,
		)
	}

	private suspend fun createFilterHeader(maxCount: Int): QuickFilter? {
		val applied = filterCoordinator.snapshot().listFilter
		val appliedTags = applied.tags
		val options = repository.getFilterOptions()
		val availableTags = options.availableTags
		// Books and comics are only on offer when the storage has both
		val kinds = options.availableContentTypes.sortedBy { it.ordinal }
		val showTags = appliedTags.isNotEmpty() || availableTags.size >= 3
		if (!showTags && kinds.isEmpty()) {
			return null
		}
		val result = ArrayList<ChipsView.ChipModel>(minOf(availableTags.size, maxCount) + kinds.size)
		kinds.mapTo(result) { type ->
			ListFilterOption.ContentType(type).toChipModel(isChecked = type in applied.types)
		}
		if (!showTags) {
			return QuickFilter(result)
		}
		appliedTags.mapTo(result) { tag ->
			ListFilterOption.Tag(tag).toChipModel(isChecked = true)
		}
		for (tag in availableTags) {
			if (result.size >= maxCount) {
				break
			}
			if (tag in appliedTags) {
				continue
			}
			result.add(ListFilterOption.Tag(tag).toChipModel(isChecked = false))
		}
		return QuickFilter(result)
	}
}
