package io.github.yomitsuapp.yomitsu.settings.sources.catalog

import io.github.yomitsuapp.parsers.model.ContentType

data class SourcesCatalogFilter(
	val section: SourcesCatalogSection = SourcesCatalogSection.ALL,
	val types: Set<ContentType>,
	val locale: String?,
	val isNewOnly: Boolean,
)
