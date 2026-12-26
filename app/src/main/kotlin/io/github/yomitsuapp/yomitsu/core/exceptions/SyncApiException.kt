package io.github.yomitsuapp.yomitsu.core.exceptions

class SyncApiException(
	message: String,
	val code: Int,
) : RuntimeException(message)
