package io.github.yomitsuapp.yomitsu.details.ui

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.mapLatest
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.plus
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.bookmarks.domain.BookmarksRepository
import io.github.yomitsuapp.yomitsu.core.model.getPreferredBranch
import io.github.yomitsuapp.yomitsu.core.model.isNsfw
import io.github.yomitsuapp.yomitsu.core.nav.MangaIntent
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.core.prefs.ListMode
import io.github.yomitsuapp.yomitsu.core.prefs.TriStateOption
import io.github.yomitsuapp.yomitsu.core.ui.util.ReversibleAction
import io.github.yomitsuapp.yomitsu.core.ui.util.ReversibleHandle
import io.github.yomitsuapp.yomitsu.core.util.ext.call
import io.github.yomitsuapp.yomitsu.core.util.ext.computeSize
import io.github.yomitsuapp.yomitsu.details.data.MangaDetails
import io.github.yomitsuapp.yomitsu.details.domain.BranchComparator
import io.github.yomitsuapp.yomitsu.details.domain.DetailsInteractor
import io.github.yomitsuapp.yomitsu.details.domain.DetailsLoadUseCase
import io.github.yomitsuapp.yomitsu.details.domain.ProgressUpdateUseCase
import io.github.yomitsuapp.yomitsu.details.domain.ReadingTimeUseCase
import io.github.yomitsuapp.yomitsu.details.domain.RelatedMangaUseCase
import io.github.yomitsuapp.yomitsu.reader.domain.PagePreloader
import io.github.yomitsuapp.yomitsu.details.ui.model.HistoryInfo
import io.github.yomitsuapp.yomitsu.details.ui.model.MangaBranch
import io.github.yomitsuapp.yomitsu.details.ui.pager.ChaptersPagesViewModel
import io.github.yomitsuapp.yomitsu.download.ui.worker.DownloadWorker
import io.github.yomitsuapp.yomitsu.history.data.HistoryRepository
import io.github.yomitsuapp.yomitsu.list.domain.MangaListMapper
import io.github.yomitsuapp.yomitsu.list.ui.model.MangaListModel
import io.github.yomitsuapp.yomitsu.local.data.LocalStorageChanges
import io.github.yomitsuapp.yomitsu.local.domain.DeleteLocalMangaUseCase
import io.github.yomitsuapp.yomitsu.local.domain.model.LocalManga
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.util.findById
import io.github.yomitsuapp.parsers.util.runCatchingCancellable
import io.github.yomitsuapp.yomitsu.reader.ui.ReaderState
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.Scrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblingInfo
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblingStatus
import io.github.yomitsuapp.yomitsu.stats.data.StatsRepository
import io.github.yomitsuapp.yomitsu.discover.data.DiscoverDismissals
import io.github.yomitsuapp.yomitsu.discover.data.DismissedIndex
import io.github.yomitsuapp.yomitsu.discover.domain.MangaDismisser
import javax.inject.Inject

@HiltViewModel
class DetailsViewModel @Inject constructor(
	private val historyRepository: HistoryRepository,
	bookmarksRepository: BookmarksRepository,
	settings: AppSettings,
	private val scrobblers: Set<@JvmSuppressWildcards Scrobbler>,
	@LocalStorageChanges localStorageChanges: SharedFlow<LocalManga?>,
	downloadScheduler: DownloadWorker.Scheduler,
	interactor: DetailsInteractor,
	savedStateHandle: SavedStateHandle,
	deleteLocalMangaUseCase: DeleteLocalMangaUseCase,
	private val relatedMangaUseCase: RelatedMangaUseCase,
	private val mangaListMapper: MangaListMapper,
	private val detailsLoadUseCase: DetailsLoadUseCase,
	private val progressUpdateUseCase: ProgressUpdateUseCase,
	private val readingTimeUseCase: ReadingTimeUseCase,
	private val pagePreloader: PagePreloader,
	statsRepository: StatsRepository,
	private val dismisser: MangaDismisser,
	dismissals: DiscoverDismissals,
) : ChaptersPagesViewModel(
	settings = settings,
	interactor = interactor,
	bookmarksRepository = bookmarksRepository,
	historyRepository = historyRepository,
	downloadScheduler = downloadScheduler,
	deleteLocalMangaUseCase = deleteLocalMangaUseCase,
	localStorageChanges = localStorageChanges,
) {

	private val intent = MangaIntent(savedStateHandle)
	private var loadingJob: Job
	val mangaId = intent.mangaId

	init {
		mangaDetails.value = intent.manga?.let { MangaDetails(it) }
	}

	val history = historyRepository.observeOne(mangaId)
		.onEach { h ->
			readingState.value = h?.let(::ReaderState)
		}.withErrorHandling()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, null)

	val favouriteCategories = interactor.observeFavourite(mangaId)
		.withErrorHandling()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, emptySet())

	val isStatsAvailable = statsRepository.observeHasStats(mangaId)
		.withErrorHandling()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, false)

	/** What the reader passed on, so that the menu does not offer it for what they already did. */
	val dismissedIndex = dismissals.observe()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, DismissedIndex.EMPTY)

	val remoteManga = MutableStateFlow<Manga?>(null)

	val historyInfo: StateFlow<HistoryInfo> = combine(
		mangaDetails,
		selectedBranch,
		history,
		interactor.observeIncognitoMode(manga),
	) { m, b, h, im ->
		val estimatedTime = readingTimeUseCase.invoke(m, b, h)
		HistoryInfo(m, b, h, im == TriStateOption.ENABLED, estimatedTime)
	}.withErrorHandling()
		.stateIn(
			scope = viewModelScope + Dispatchers.Default,
			started = SharingStarted.Eagerly,
			initialValue = HistoryInfo(null, null, null, false, null),
		)

	val localSize = mangaDetails
		.map { it?.local }
		.distinctUntilChanged()
		.combine(localStorageChanges.onStart { emit(null) }) { x, _ -> x }
		.map { local ->
			if (local != null) {
				runCatchingCancellable {
					local.file.computeSize()
				}.getOrDefault(0L)
			} else {
				0L
			}
		}.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.WhileSubscribed(5000), 0L)

	val isScrobblingAvailable: Boolean
		get() = scrobblers.any { it.isEnabled }

	val scrobblingInfo: StateFlow<List<ScrobblingInfo>> = interactor.observeScrobblingInfo(mangaId)
		.withErrorHandling()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, emptyList())

	private val relatedRefresh = MutableStateFlow(0)

	/** Survives the screen going away and coming back from the reader, which should not cost requests again. */
	@Volatile
	private var loadedRelated: List<Manga>? = null

	/**
	 * Only once the manga itself is done and the reader has stayed a moment, and only while this screen is
	 * showing: it takes requests to the same sites, and someone heading straight for the reader never sees it.
	 */
	val relatedManga: StateFlow<List<MangaListModel>> = relatedRefresh.mapLatest {
		loadingJob.join()
		val seed = manga.value
		if (seed == null || !settings.isRelatedMangaEnabled) {
			return@mapLatest emptyList()
		}
		val related = loadedRelated ?: run {
			delay(RELATED_DELAY_MS)
			relatedMangaUseCase(seed).orEmpty().also { loadedRelated = it }
		}
		mangaListMapper.toListModelList(
			manga = if (settings.isNsfwContentDisabled) related.filterNot { it.isNsfw() } else related,
			mode = ListMode.GRID,
		)
	}.withErrorHandling()
		.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.WhileSubscribed(), emptyList())

	val tags = manga.mapLatest {
		mangaListMapper.mapTags(it?.tags.orEmpty())
	}.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, emptyList())

	val branches: StateFlow<List<MangaBranch>> = combine(
		mangaDetails,
		selectedBranch,
		history,
	) { m, b, h ->
		val c = m?.chapters
		if (c.isNullOrEmpty()) {
			return@combine emptyList()
		}
		val currentBranch = h?.let { m.allChapters.findById(it.chapterId) }?.branch
		c.map { x ->
			MangaBranch(
				name = x.key,
				count = x.value.size,
				isSelected = x.key == b,
				isCurrent = h != null && x.key == currentBranch,
			)
		}.sortedWith(BranchComparator())
	}.stateIn(viewModelScope + Dispatchers.Default, SharingStarted.Eagerly, emptyList())

	val selectedBranchValue: String?
		get() = selectedBranch.value

	init {
		loadingJob = doLoad(force = false)
		launchJob(Dispatchers.Default + SkipErrors) {
			val manga = mangaDetails.firstOrNull { !it?.chapters.isNullOrEmpty() } ?: return@launchJob
			val h = history.firstOrNull()
			if (h != null) {
				progressUpdateUseCase(manga.toManga())
			}
		}
		launchJob(Dispatchers.Default + SkipErrors) {
			val details = mangaDetails.firstOrNull { !it?.chapters.isNullOrEmpty() } ?: return@launchJob
			val manga = details.toManga()
			val history = historyRepository.getOne(manga)
			val inProgress = history?.let { manga.findChapterById(it.chapterId) }
			val chapter = inProgress
				?: manga.getChapters(manga.getPreferredBranch(null)).firstOrNull()
				?: return@launchJob
			pagePreloader.preload(
				manga = manga,
				chapter = chapter,
				startPage = if (inProgress != null) history.page else 0,
				withImages = history != null,
			)
		}
		launchJob(Dispatchers.Default) {
			val manga = mangaDetails.firstOrNull { it != null && it.isLocal } ?: return@launchJob
			remoteManga.value = interactor.findRemote(manga.toManga())
		}
	}

	fun reload() {
		loadingJob.cancel()
		loadingJob = doLoad(force = true)
		loadedRelated = null
		relatedRefresh.value++
	}

	private val scrobbleUpdateJobs = java.util.EnumMap<io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService, Job>(
		io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService::class.java,
	)

	fun updateScrobbling(index: Int, rating: Float, status: ScrobblingStatus?) {
		val scrobbler = getScrobbler(index) ?: return
		scrobbleUpdateJobs[scrobbler.scrobblerService]?.cancel()
		scrobbleUpdateJobs[scrobbler.scrobblerService] = launchJob(Dispatchers.Default) {
			scrobbler.updateScrobblingInfo(
				mangaId = mangaId,
				rating = rating,
				status = status,
				comment = null,
			)
		}
	}

	fun unregisterScrobbling(index: Int) {
		val scrobbler = getScrobbler(index) ?: return
		launchJob(Dispatchers.Default) {
			scrobbler.unregisterScrobbling(
				mangaId = mangaId,
			)
		}
	}

	/** "Not interested", from the menu of a manga the reader has not saved or read. */
	fun dismissFromSuggestions() {
		val manga = getMangaOrNull() ?: return
		launchJob(Dispatchers.Default) {
			val key = dismisser.dismiss(manga)
			onActionDone.call(ReversibleAction(R.string.removed_from_suggestions, ReversibleHandle { dismisser.undo(key) }))
		}
	}

	fun removeFromHistory() {
		launchJob(Dispatchers.Default) {
			val handle = historyRepository.delete(setOf(mangaId))
			onActionDone.call(ReversibleAction(R.string.removed_from_history, handle))
		}
	}

	private fun doLoad(force: Boolean) = launchLoadingJob(Dispatchers.Default) {
		var defaultBranch: DefaultBranch? = null
		detailsLoadUseCase.invoke(intent, force)
			.onEach {
				if (it.allChapters.isEmpty()) {
					return@onEach
				}
				// The first list is usually the stored one, then comes the one just loaded from the source. Pick the
				// default branch again when the one picked from the stored list is not in the new one (the source
				// renamed its branches), or when it was not picked from the history and the user has kept it.
				val picked = defaultBranch
				val current = selectedBranch.value
				if (picked == null || current !in it.chapters || (current == picked.name && !picked.isFromHistory)) {
					val manga = it.toManga()
					val hist = historyRepository.getOne(manga)
					val branch = manga.getPreferredBranch(hist)
					selectedBranch.value = branch
					defaultBranch = DefaultBranch(
						name = branch,
						isFromHistory = hist != null && manga.findChapterById(hist.chapterId) != null,
					)
				}
			}.collect {
				mangaDetails.value = it
			}
	}

	private class DefaultBranch(val name: String?, val isFromHistory: Boolean)

	private companion object {

		const val RELATED_DELAY_MS = 1_500L
	}

	private fun getScrobbler(index: Int): Scrobbler? {
		val info = scrobblingInfo.value.getOrNull(index)
		val scrobbler = if (info != null) {
			scrobblers.find { it.scrobblerService == info.scrobbler && it.isEnabled }
		} else {
			null
		}
		if (scrobbler == null) {
			errorEvent.call(IllegalStateException("Scrobbler [$index] is not available"))
		}
		return scrobbler
	}
}
