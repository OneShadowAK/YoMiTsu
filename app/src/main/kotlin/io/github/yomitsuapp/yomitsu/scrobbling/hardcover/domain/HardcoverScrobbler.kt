package io.github.yomitsuapp.yomitsu.scrobbling.hardcover.domain

import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.parser.MangaRepository
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.Scrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblingStatus
import io.github.yomitsuapp.yomitsu.scrobbling.hardcover.data.HardcoverRepository
import javax.inject.Inject
import javax.inject.Singleton

private const val RATING_MAX = 5f

@Singleton
class HardcoverScrobbler @Inject constructor(
	private val repository: HardcoverRepository,
	db: MangaDatabase,
	mangaRepositoryFactory: MangaRepository.Factory,
) : Scrobbler(db, ScrobblerService.HARDCOVER, repository, mangaRepositoryFactory) {

	init {
		statuses[ScrobblingStatus.PLANNED] = "1"
		statuses[ScrobblingStatus.READING] = "2"
		statuses[ScrobblingStatus.COMPLETED] = "3"
		statuses[ScrobblingStatus.ON_HOLD] = "4"
		statuses[ScrobblingStatus.DROPPED] = "5"
	}

	override suspend fun updateScrobblingInfo(
		mangaId: Long,
		rating: Float,
		status: ScrobblingStatus?,
		comment: String?,
	) {
		val entity = db.getScrobblingDao().find(scrobblerService.id, mangaId)
		requireNotNull(entity) { "Scrobbling info for manga $mangaId not found" }
		repository.updateRate(
			rateId = entity.id,
			mangaId = entity.mangaId,
			rating = rating * RATING_MAX,
			status = statuses[status],
			comment = comment,
		)
	}
}
