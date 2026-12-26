package io.github.yomitsuapp.yomitsu.settings.sources.catalog

import androidx.annotation.StringRes
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.model.BOOK_CONTENT_TYPE
import io.github.yomitsuapp.yomitsu.core.model.isTextContentType
import io.github.yomitsuapp.parsers.model.ContentType
import java.util.EnumSet

/** Top-level tabs in [SourcesCatalogActivity] separating visual manga/comics from text books/novels. */
enum class SourcesCatalogSection(@StringRes val titleResId: Int) {

	ALL(R.string.all),
	COMICS(R.string.comics_and_manga),
	BOOKS_NOVELS(R.string.books_and_novels),
	;

	fun matches(type: ContentType): Boolean = when (this) {
		ALL -> true
		COMICS -> !type.isTextContentType()
		BOOKS_NOVELS -> type.isTextContentType()
	}

	/**
	 * Resolves the effective [ContentType] filter to query for this section combined with any
	 * individually checked [selectedTypes]. Returns an empty set only when [this] is [ALL] and no
	 * specific chips are selected.
	 */
	fun effectiveTypes(selectedTypes: Set<ContentType>): Set<ContentType> {
		val matchingSelected = selectedTypes.filterTo(EnumSet.noneOf(ContentType::class.java)) { matches(it) }
		if (matchingSelected.isNotEmpty()) {
			return matchingSelected
		}
		return when (this) {
			ALL -> emptySet()
			COMICS -> ContentType.entries.filterTo(EnumSet.noneOf(ContentType::class.java)) { !it.isTextContentType() }
			BOOKS_NOVELS -> EnumSet.of(ContentType.NOVEL).apply {
				BOOK_CONTENT_TYPE?.let(::add)
			}
		}
	}

	companion object {

		fun fromName(name: String?): SourcesCatalogSection = entries.firstOrNull { it.name == name } ?: ALL
	}
}
