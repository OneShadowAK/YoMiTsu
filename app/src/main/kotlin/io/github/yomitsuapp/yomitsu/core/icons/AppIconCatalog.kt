package io.github.yomitsuapp.yomitsu.core.icons

import androidx.annotation.DrawableRes
import io.github.yomitsuapp.yomitsu.R

enum class IconCategory(val label: String) {
	ORIGINAL("Original"),
	READER("Reader"),
	STREAMER("Streamer & Gaming"),
	MOBILE("Mobile & Tablet"),
	COZY("Cozy & Japanese"),
	MINIMAL("Minimal & Neon"),
}

data class AppIconEntry(
	val id: String,
	val title: String,
	val subtitle: String,
	val category: IconCategory,
	val aliasSuffix: String,
	@DrawableRes val previewRes: Int,
	val pairedAnimationId: String,
	val isDefault: Boolean = false,
)

object AppIconCatalog {

	const val ALIAS_PACKAGE_PREFIX = "io.github.yomitsuapp.yomitsu.launcher."

	val entries: List<AppIconEntry> = listOf(
		// Original / Default
		AppIconEntry("digital_neko", "Digital Neko", "Cat & laptop under sakura blanket", IconCategory.ORIGINAL, "DigitalNeko", R.drawable.ic_neko_digital_neko, "digital_neko", isDefault = true),
		AppIconEntry("yomitsu_crest", "YoMiTsu Crest", "Neon paw & sakura emblem", IconCategory.ORIGINAL, "YoMiTsuCrest", R.drawable.ic_neko_yomitsu_crest, "purple_paw"),
		AppIconEntry("laptop_peek", "Peek Neko", "Curious cat peeking over laptop", IconCategory.ORIGINAL, "LaptopPeek", R.drawable.ic_neko_laptop_peek, "digital_neko"),
		AppIconEntry("portal_neko", "Portal Neko", "Cat emerging from purple portal", IconCategory.ORIGINAL, "PortalNeko", R.drawable.ic_neko_portal_neko, "portal_neko"),
		AppIconEntry("cozy_laptop", "Cozy Laptop", "Midnight blanket laptop session", IconCategory.ORIGINAL, "CozyLaptop", R.drawable.ic_neko_cozy_laptop, "cozy_kotatsu"),

		// Reader
		AppIconEntry("midnight_reader", "Midnight Reader", "Open book & warm night mug", IconCategory.READER, "MidnightReader", R.drawable.ic_neko_midnight_reader, "midnight_reader"),
		AppIconEntry("manga_companion", "Manga Companion", "Sleeping on stacked volumes", IconCategory.READER, "MangaCompanion", R.drawable.ic_neko_manga_companion, "midnight_reader"),
		AppIconEntry("scholar_neko", "Scholar Neko", "Taking notes under purple glow", IconCategory.READER, "ScholarNeko", R.drawable.ic_neko_scholar_neko, "story_universe"),
		AppIconEntry("bookmark_cat", "Bookmark Cat", "Peeking out of a paw grimoire", IconCategory.READER, "BookmarkCat", R.drawable.ic_neko_bookmark_cat, "midnight_reader"),
		AppIconEntry("sakura_reader", "Sakura Reader", "Reading amidst falling petals", IconCategory.READER, "SakuraReader", R.drawable.ic_neko_sakura_reader, "sakura_night"),
		AppIconEntry("library_neko", "Library Neko", "Quiet midnight bookshelf nook", IconCategory.READER, "LibraryNeko", R.drawable.ic_neko_library_neko, "story_universe"),
		AppIconEntry("book_heart", "Book Heart", "Resting lovingly on favorite reads", IconCategory.READER, "BookHeart", R.drawable.ic_neko_book_heart, "midnight_reader"),
		AppIconEntry("book_nap", "Book Nap", "Catnap atop a tall chapter stack", IconCategory.READER, "BookNap", R.drawable.ic_neko_book_nap, "cozy_kotatsu"),
		AppIconEntry("melody_books", "Melody Books", "Reading beats on stacked novels", IconCategory.READER, "MelodyBooks", R.drawable.ic_neko_melody_books, "story_universe"),

		// Streamer & Gaming
		AppIconEntry("night_streamer", "Night Streamer", "Headphones & glowing play screen", IconCategory.STREAMER, "NightStreamer", R.drawable.ic_neko_night_streamer, "cinematic_neko"),
		AppIconEntry("cinematic_neko", "Cinematic Neko", "Cozy inside a retro TV frame", IconCategory.STREAMER, "CinematicNeko", R.drawable.ic_neko_cinematic_neko, "cinematic_neko"),
		AppIconEntry("drama_night", "Drama Night", "Peeking through velvet curtains", IconCategory.STREAMER, "DramaNight", R.drawable.ic_neko_drama_night, "cinematic_neko"),
		AppIconEntry("gamer_neko", "Gamer Neko", "Ready for late-night quests", IconCategory.STREAMER, "GamerNeko", R.drawable.ic_neko_gamer_neko, "neon_neko"),
		AppIconEntry("audio_neko", "Audio Neko", "Headphones & purple TTS waveform", IconCategory.STREAMER, "AudioNeko", R.drawable.ic_neko_audio_neko, "neon_neko"),
		AppIconEntry("popcorn_neko", "Popcorn Neko", "Movie night popcorn & soda", IconCategory.STREAMER, "PopcornNeko", R.drawable.ic_neko_popcorn_neko, "cinematic_neko"),
		AppIconEntry("clapper_neko", "Director Neko", "Neon film clapperboard slate", IconCategory.STREAMER, "ClapperNeko", R.drawable.ic_neko_clapper_neko, "cinematic_neko"),
		AppIconEntry("lo_fi_neko", "Lo-Fi Neko", "Late-night streaming & music", IconCategory.STREAMER, "LoFiNeko", R.drawable.ic_neko_lo_fi_neko, "digital_neko"),

		// Mobile & Tablet
		AppIconEntry("pocket_neko", "Pocket Neko", "Hoodie cat with smartphone", IconCategory.MOBILE, "PocketNeko", R.drawable.ic_neko_pocket_neko, "pocket_neko"),
		AppIconEntry("tablet_companion", "Tablet Companion", "Curled on a glowing tablet", IconCategory.MOBILE, "TabletCompanion", R.drawable.ic_neko_tablet_companion, "tablet_companion"),
		AppIconEntry("beanbag_neko", "Beanbag Neko", "Lounging with late-night chapters", IconCategory.MOBILE, "BeanbagNeko", R.drawable.ic_neko_beanbag_neko, "pocket_neko"),
		AppIconEntry("paw_phone", "Paw Phone", "Holding a paw-printed smartphone", IconCategory.MOBILE, "PawPhone", R.drawable.ic_neko_paw_phone, "pocket_neko"),
		AppIconEntry("hoodie_scroll", "Hoodie Neko", "Scrolling chapters under a hood", IconCategory.MOBILE, "HoodieScroll", R.drawable.ic_neko_hoodie_scroll, "cozy_kotatsu"),
		AppIconEntry("stylus_neko", "Stylus Neko", "Sketching on a midnight tablet", IconCategory.MOBILE, "StylusNeko", R.drawable.ic_neko_stylus_neko, "tablet_companion"),

		// Cozy & Japanese
		AppIconEntry("moonlight_dream", "Moonlight Dream", "Curled on a crescent moon", IconCategory.COZY, "MoonlightDream", R.drawable.ic_neko_moonlight_dream, "moonlight_dream"),
		AppIconEntry("shrine_neko", "Shrine Neko", "Torii gate under a full moon", IconCategory.COZY, "ShrineNeko", R.drawable.ic_neko_shrine_neko, "sakura_night"),
		AppIconEntry("window_neko", "Window Neko", "Night shoji window & hot drink", IconCategory.COZY, "WindowNeko", R.drawable.ic_neko_window_neko, "cozy_kotatsu"),
		AppIconEntry("cloud_dream", "Cloud Dream", "Napping on a lavender cloud", IconCategory.COZY, "CloudDream", R.drawable.ic_neko_cloud_dream, "moonlight_dream"),
		AppIconEntry("pagoda_moon", "Pagoda Moon", "Gazing at pagoda silhouettes", IconCategory.COZY, "PagodaMoon", R.drawable.ic_neko_pagoda_moon, "moonlight_dream"),
		AppIconEntry("sakura_crescent", "Sakura Moon", "Blossoms around a crescent moon", IconCategory.COZY, "SakuraCrescent", R.drawable.ic_neko_sakura_crescent, "sakura_night"),
		AppIconEntry("blossom_orbit", "Blossom Orbit", "Sleeping in a sakura moon wreath", IconCategory.COZY, "BlossomOrbit", R.drawable.ic_neko_blossom_orbit, "sakura_night"),

		// Minimal & Neon
		AppIconEntry("neon_neko", "Neon Neko", "Glowing cat silhouette & play", IconCategory.MINIMAL, "NeonNeko", R.drawable.ic_neko_neon_neko, "neon_neko"),
		AppIconEntry("silent_night", "Silent Night", "Minimal cat ears & guiding star", IconCategory.MINIMAL, "SilentNight", R.drawable.ic_neko_silent_night, "neon_neko"),
	)

	val defaultIcon: AppIconEntry = entries.first()

	fun findById(id: String?): AppIconEntry =
		entries.firstOrNull { it.id == id } ?: defaultIcon
}
