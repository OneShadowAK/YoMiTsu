package io.github.yomitsuapp.yomitsu.scrobbling.common.domain

import io.github.yomitsuapp.yomitsu.scrobbling.anilist.data.AniListRepository
import io.github.yomitsuapp.yomitsu.scrobbling.comick.data.ComickRepository
import io.github.yomitsuapp.yomitsu.scrobbling.common.data.ScrobblerRepository
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService
import io.github.yomitsuapp.yomitsu.scrobbling.hardcover.data.HardcoverRepository
import io.github.yomitsuapp.yomitsu.scrobbling.kitsu.data.KitsuRepository
import io.github.yomitsuapp.yomitsu.scrobbling.mal.data.MALRepository
import io.github.yomitsuapp.yomitsu.scrobbling.mangabaka.data.MangaBakaRepository
import io.github.yomitsuapp.yomitsu.scrobbling.mock.data.MockScrobblerRepository
import io.github.yomitsuapp.yomitsu.scrobbling.shikimori.data.ShikimoriRepository
import javax.inject.Inject
import javax.inject.Provider

class ScrobblerRepositoryMap @Inject constructor(
	private val shikimoriRepository: Provider<ShikimoriRepository>,
	private val aniListRepository: Provider<AniListRepository>,
	private val malRepository: Provider<MALRepository>,
	private val kitsuRepository: Provider<KitsuRepository>,
	private val comickRepository: Provider<ComickRepository>,
	private val mangaBakaRepository: Provider<MangaBakaRepository>,
	private val hardcoverRepository: Provider<HardcoverRepository>,
	private val mockRepository: Provider<MockScrobblerRepository>,
) {

	operator fun get(scrobblerService: ScrobblerService): ScrobblerRepository = when (scrobblerService) {
		ScrobblerService.SHIKIMORI -> shikimoriRepository
		ScrobblerService.ANILIST -> aniListRepository
		ScrobblerService.MAL -> malRepository
		ScrobblerService.KITSU -> kitsuRepository
		ScrobblerService.COMICK -> comickRepository
		ScrobblerService.MANGABAKA -> mangaBakaRepository
		ScrobblerService.HARDCOVER -> hardcoverRepository
		ScrobblerService.MOCK -> mockRepository
	}.get()
}
