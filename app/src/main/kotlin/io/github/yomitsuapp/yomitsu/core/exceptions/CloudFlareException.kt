package io.github.yomitsuapp.yomitsu.core.exceptions

import okio.IOException
import io.github.yomitsuapp.parsers.model.MangaSource

abstract class CloudFlareException(
	message: String,
	val state: Int,
) : IOException(message) {

	abstract val url: String

	abstract val source: MangaSource
}
