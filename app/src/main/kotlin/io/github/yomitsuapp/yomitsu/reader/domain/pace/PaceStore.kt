package io.github.yomitsuapp.yomitsu.reader.domain.pace

import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings

/** Keeps what the pace estimator has learned in the app settings. */
class PaceStore(private val settings: AppSettings) {

	fun loadWebtoon(): List<WebtoonWindow> = PaceCodec.decodeWebtoon(settings.paceWebtoon)

	fun loadPaged(): List<Float> = PaceCodec.decodePaged(settings.pacePaged)

	fun save(estimator: PaceEstimator) {
		settings.paceWebtoon = PaceCodec.encodeWebtoon(estimator.webtoonData)
		settings.pacePaged = PaceCodec.encodePaged(estimator.pagedData)
	}
}
