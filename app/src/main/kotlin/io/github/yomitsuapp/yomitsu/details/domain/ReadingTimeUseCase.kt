package io.github.yomitsuapp.yomitsu.details.domain

import io.github.yomitsuapp.yomitsu.core.model.MangaHistory
import io.github.yomitsuapp.yomitsu.core.model.isStreamingDomain
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.details.data.MangaDetails
import io.github.yomitsuapp.yomitsu.details.data.ReadingTime
import io.github.yomitsuapp.parsers.util.findById
import io.github.yomitsuapp.yomitsu.stats.data.StatsRepository
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import kotlin.math.roundToInt

class ReadingTimeUseCase @Inject constructor(
	private val settings: AppSettings,
	private val statsRepository: StatsRepository,
) {

	suspend operator fun invoke(manga: MangaDetails?, branch: String?, history: MangaHistory?): ReadingTime? {
		if (!settings.isReadingTimeEstimationEnabled) {
			return null
		}
		val chapters = manga?.chapters?.get(branch)
		if (chapters.isNullOrEmpty()) {
			return null
		}
		val isOnHistoryBranch = history != null && chapters.findById(history.chapterId) != null
		val isStreaming = manga.toManga().source.isStreamingDomain()
		// ~24 min per episode for streaming media, page-based estimate for comics/novels.
		var averageTimeSec: Int = if (isStreaming) {
			24 * 60 * chapters.size
		} else {
			20 /* pages */ * getSecondsPerPage(manga.id) * chapters.size
		}
		if (isOnHistoryBranch) {
			averageTimeSec = (averageTimeSec * (1f - history.percent)).roundToInt()
		}
		if (averageTimeSec < 60) {
			return null
		}
		return ReadingTime(
			minutes = (averageTimeSec / 60) % 60,
			hours = averageTimeSec / 3600,
			isContinue = isOnHistoryBranch,
		)
	}

	private suspend fun getSecondsPerPage(mangaId: Long): Int {
		var time = if (settings.isStatsEnabled) {
			TimeUnit.MILLISECONDS.toSeconds(statsRepository.getTimePerPage(mangaId)).toInt()
		} else {
			0
		}
		if (time == 0) {
			time = 10 // default
		}
		return time
	}
}
