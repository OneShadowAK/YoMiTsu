package io.github.yomitsuapp.yomitsu.core.exceptions

import io.github.yomitsuapp.yomitsu.core.model.UnknownMangaSource
import io.github.yomitsuapp.parsers.model.MangaSource
import io.github.yomitsuapp.parsers.network.CloudFlareHelper

class CloudFlareBlockedException(
	override val url: String,
	source: MangaSource?,
) : CloudFlareException("Blocked by CloudFlare", CloudFlareHelper.PROTECTION_BLOCKED) {

	override val source: MangaSource = source ?: UnknownMangaSource
}
