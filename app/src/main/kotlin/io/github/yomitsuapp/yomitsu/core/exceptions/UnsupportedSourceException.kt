package io.github.yomitsuapp.yomitsu.core.exceptions

import io.github.yomitsuapp.parsers.model.Manga

class UnsupportedSourceException(
	message: String?,
	val manga: Manga?,
) : IllegalArgumentException(message)
