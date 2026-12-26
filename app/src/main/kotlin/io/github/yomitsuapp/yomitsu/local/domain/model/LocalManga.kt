package io.github.yomitsuapp.yomitsu.local.domain.model

import android.net.Uri
import androidx.core.net.toFile
import androidx.core.net.toUri
import io.github.yomitsuapp.yomitsu.core.util.ext.contains
import io.github.yomitsuapp.yomitsu.core.util.ext.creationTime
import io.github.yomitsuapp.yomitsu.local.data.LocalKind
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.model.MangaTag
import java.io.File

data class LocalManga(
	val manga: Manga,
	val file: File = manga.url.toUri().toFile(),
	/** Told by the parser when it listed the title, so that no archive has to be opened again to know. */
	val kind: LocalKind = LocalKind.COMIC,
) {

	var createdAt: Long = -1L
		private set
		get() {
			if (field == -1L) {
				field = file.creationTime
			}
			return field
		}

	fun toUri(): Uri = manga.url.toUri()

	fun isMatchesQuery(query: String): Boolean {
		return manga.title.contains(query, ignoreCase = true) ||
			manga.altTitles.contains(query, ignoreCase = true) ||
			manga.authors.contains(query, ignoreCase = true)
	}

	fun containsTags(tags: Collection<String>): Boolean {
		return tags.all { tag -> tag in manga.tags }
	}

	fun containsAnyTag(tags: Collection<String>): Boolean {
		return tags.any { tag -> tag in manga.tags }
	}

	private operator fun Collection<MangaTag>.contains(title: String): Boolean {
		return any { it.title.equals(title, ignoreCase = true) }
	}

	override fun toString(): String {
		return "LocalManga(${file.path}: ${manga.title})"
	}
}
