package io.github.yomitsuapp.yomitsu.favourites.domain

import dagger.assisted.Assisted
import io.github.yomitsuapp.yomitsu.core.model.BOOK_CONTENT_TYPE
import dagger.assisted.AssistedFactory
import dagger.assisted.AssistedInject
import io.github.yomitsuapp.yomitsu.core.os.NetworkState
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.list.domain.ListFilterOption
import io.github.yomitsuapp.yomitsu.list.domain.MangaListQuickFilter
import io.github.yomitsuapp.parsers.model.ContentType
import io.github.yomitsuapp.parsers.model.MangaState

class FavoritesListQuickFilter @AssistedInject constructor(
	@Assisted private val categoryId: Long,
	private val settings: AppSettings,
	private val repository: FavouritesRepository,
	networkState: NetworkState,
) : MangaListQuickFilter(settings) {

	init {
		setFilterOption(ListFilterOption.Downloaded, !networkState.value)
	}

	override suspend fun getAvailableFilterOptions(): List<ListFilterOption> = buildList {
		add(ListFilterOption.Downloaded)
		if (settings.isTrackerEnabled) {
			add(ListFilterOption.Macro.NEW_CHAPTERS)
		}
		add(ListFilterOption.Macro.COMPLETED)
		add(ListFilterOption.State(MangaState.ONGOING))
		add(ListFilterOption.State(MangaState.FINISHED))
		val presentStates = repository.findStates(categoryId)
		for (state in EXTRA_STATES) {
			if (state in presentStates) {
				add(ListFilterOption.State(state))
			}
		}
		add(ListFilterOption.ContentType(ContentType.MANGA))
		add(ListFilterOption.ContentType(ContentType.MANHWA))
		add(ListFilterOption.ContentType(ContentType.MANHUA))
		add(ListFilterOption.ContentType(ContentType.NOVEL))
		BOOK_CONTENT_TYPE?.let { add(ListFilterOption.ContentType(it)) }
		val popularTags = repository.findPopularTagTitles(categoryId, 3)
		if (popularTags.isNotEmpty()) {
			add(ListFilterOption.Genres)
			popularTags.mapTo(this) {
				ListFilterOption.TagTitle(it)
			}
		}
		repository.findPopularSources(categoryId, 3).mapTo(this) {
			ListFilterOption.Source(it)
		}
	}

	private companion object {

		val EXTRA_STATES = listOf(MangaState.PAUSED, MangaState.ABANDONED, MangaState.UPCOMING)
	}

	@AssistedFactory
	interface Factory {

		fun create(categoryId: Long): FavoritesListQuickFilter
	}
}
