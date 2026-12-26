package io.github.yomitsuapp.yomitsu.core.exceptions

import okhttp3.Headers
import io.github.yomitsuapp.yomitsu.core.model.UnknownMangaSource
import io.github.yomitsuapp.parsers.model.MangaSource
import io.github.yomitsuapp.parsers.network.CloudFlareHelper

class CloudFlareProtectedException(
	override val url: String,
	source: MangaSource?,
	@Transient val headers: Headers,
) : CloudFlareException("Protected by CloudFlare", CloudFlareHelper.PROTECTION_CAPTCHA) {

	override val source: MangaSource = source ?: UnknownMangaSource
}
