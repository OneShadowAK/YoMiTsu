package io.github.yomitsuapp.yomitsu.core.model

import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.model.MangaSource
import io.github.yomitsuapp.parsers.model.MediaDomain
import io.github.yomitsuapp.parsers.model.ParserMangaSource
import io.github.yomitsuapp.parsers.model.mediaDomain as contentMediaDomain

/**
 * Resolves the YoMiTsu [MediaDomain] (`COMIC`, `NOVEL`, `ANIME`, `DONGHUA`, `DRAMA`)
 * for any [MangaSource]. Upstream comic parsers and local archives default to [MediaDomain.COMIC].
 */
val MangaSource.mediaDomain: MediaDomain
	get() = when (this) {
		is MangaSourceInfo -> mangaSource.mediaDomain
		is ParserMangaSource -> this.contentType.contentMediaDomain
		else -> when (name.uppercase()) {
			"SONICMTL", "ONENOVEL", "WTRLAB", "NOVELHALL", "NOVGO", "NOVELBUDDY" -> MediaDomain.NOVEL
			"ANIMEXIN", "DONGHUASTREAM", "DONGHUAWORLD", "LUCIFERDONGHUA" -> MediaDomain.DONGHUA
			"ANILISTANIME", "HIANIME" -> MediaDomain.ANIME
			"DRAMACOOL", "KISSKH", "ASIANC", "MYASIANTV", "DRAMAHQ" -> MediaDomain.DRAMA
			else -> MediaDomain.COMIC
		}
	}

val Manga.mediaDomain: MediaDomain
	get() = when {
		source.mediaDomain != MediaDomain.COMIC -> source.mediaDomain
		isBookOrNovel() -> MediaDomain.NOVEL
		else -> MediaDomain.COMIC
	}

fun MangaSource.isStreamingDomain(): Boolean = when (mediaDomain) {
	MediaDomain.ANIME, MediaDomain.DONGHUA, MediaDomain.DRAMA -> true
	MediaDomain.COMIC, MediaDomain.NOVEL -> false
}

fun Manga.isStreamingMedia(): Boolean = source.isStreamingDomain()

fun MediaDomain.displayLabel(): String = when (this) {
	MediaDomain.COMIC -> "Comics"
	MediaDomain.NOVEL -> "Novels"
	MediaDomain.ANIME -> "Anime"
	MediaDomain.DONGHUA -> "Donghua"
	MediaDomain.DRAMA -> "Dramas"
}
