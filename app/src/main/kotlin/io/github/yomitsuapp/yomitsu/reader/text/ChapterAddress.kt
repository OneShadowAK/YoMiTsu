package io.github.yomitsuapp.yomitsu.reader.text

import io.github.yomitsuapp.yomitsu.core.parser.MangaRepository
import io.github.yomitsuapp.yomitsu.core.parser.ParserMangaRepository
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.model.MangaChapter
import io.github.yomitsuapp.parsers.model.MangaPage
import java.net.IDN

/**
 * The public address of a chapter of a novel or book source, against which what the chapter leaves relative is made
 * absolute. Reading online and downloading must agree on it, so that both are in one place.
 */
object ChapterAddress {

	/** The site's own address, from the domain the parser currently uses, else the title's public link. */
	fun siteBase(manga: Manga, repository: MangaRepository): String {
		val domain = (repository as? ParserMangaRepository)?.domain
		return if (domain.isNullOrBlank()) manga.publicUrl else "https://${IDN.toASCII(domain)}/"
	}

	fun publicUrl(manga: Manga, repository: MangaRepository, page: MangaPage, chapter: MangaChapter): String =
		RemoteText.absolutize(siteBase(manga, repository), page.url.ifBlank { chapter.url })

	/**
	 * The same without asking the site for the chapter's page, for telling which chapter a link leads to: the chapter's
	 * own address, which is what a novel source gives for its page as well.
	 */
	fun publicUrl(manga: Manga, repository: MangaRepository, chapter: MangaChapter): String =
		RemoteText.absolutize(siteBase(manga, repository), chapter.url)
}
