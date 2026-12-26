package io.github.yomitsuapp.yomitsu.reader.text

import io.github.yomitsuapp.yomitsu.core.model.isLocal
import io.github.yomitsuapp.yomitsu.core.model.isTextContent
import io.github.yomitsuapp.yomitsu.core.model.isTextPageUrl
import io.github.yomitsuapp.yomitsu.local.data.hasEpubExtension
import io.github.yomitsuapp.parsers.model.Manga

/**
 * Whether this title is a book to be read as text. It is a cheap test on purpose, as it runs for every title the image
 * reader is asked to open: the title is from a novel or book source, the file is an EPUB, or the first chapter is a text
 * document of the book.
 */
fun Manga.isTextBook(): Boolean {
	// The chapters of a novel or book source are fetched by the text reader itself
	if (isTextContent()) {
		return true
	}
	if (!isLocal) {
		return false
	}
	if (hasEpubExtension(url.substringBefore('#').substringBefore('?'))) {
		return true
	}
	val first = chapters?.firstOrNull() ?: return false
	return isTextPageUrl(first.url)
}
