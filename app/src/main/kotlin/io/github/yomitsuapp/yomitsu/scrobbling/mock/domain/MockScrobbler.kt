package io.github.yomitsuapp.yomitsu.scrobbling.mock.domain

import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.parser.MangaRepository
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.Scrobbler
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblingStatus
import io.github.yomitsuapp.yomitsu.scrobbling.mock.data.MockScrobblerRepository
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class MockScrobbler @Inject constructor(
	private val repository: MockScrobblerRepository,
	db: MangaDatabase,
	mangaRepositoryFactory: MangaRepository.Factory,
) : Scrobbler(db, ScrobblerService.MOCK, repository, mangaRepositoryFactory) {

	init {
		statuses[ScrobblingStatus.PLANNED] = "PLANNING"
		statuses[ScrobblingStatus.READING] = "CURRENT"
		statuses[ScrobblingStatus.RE_READING] = "REPEATING"
		statuses[ScrobblingStatus.COMPLETED] = "COMPLETED"
		statuses[ScrobblingStatus.ON_HOLD] = "PAUSED"
		statuses[ScrobblingStatus.DROPPED] = "DROPPED"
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
			rating = rating,
			status = statuses[status],
			comment = comment,
		)
	}
}
