package io.github.yomitsuapp.yomitsu.core.exceptions

import okio.IOException
import io.github.yomitsuapp.parsers.model.MangaSource

class InteractiveActionRequiredException(
	val source: MangaSource,
	val url: String,
) : IOException("Interactive action is required for ${source.name}")
