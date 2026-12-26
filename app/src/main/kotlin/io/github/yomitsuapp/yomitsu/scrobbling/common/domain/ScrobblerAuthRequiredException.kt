package io.github.yomitsuapp.yomitsu.scrobbling.common.domain

import okio.IOException
import io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model.ScrobblerService

class ScrobblerAuthRequiredException(
	val scrobbler: ScrobblerService,
) : IOException()
