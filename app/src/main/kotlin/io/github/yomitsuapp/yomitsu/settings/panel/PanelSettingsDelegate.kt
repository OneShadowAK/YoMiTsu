package io.github.yomitsuapp.yomitsu.settings.panel

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import dagger.hilt.android.qualifiers.ApplicationContext
import io.github.yomitsuapp.parsers.model.MediaDomain
import javax.inject.Inject
import javax.inject.Singleton

enum class PanelKind(
	val id: String,
	val title: String,
	val prefsName: String,
	val mediaDomain: MediaDomain?,
) {
	COMIC("comic", "YoMiTsu Comic", "prefs_comic", MediaDomain.COMIC),
	NOVEL("novel", "YoMiTsu Novel", "prefs_novel", MediaDomain.NOVEL),
	ANIME("anime", "YoMiTsu Anime", "prefs_anime", MediaDomain.ANIME),
	DONGHUA("donghua", "YoMiTsu Donghua", "prefs_donghua", MediaDomain.DONGHUA),
	DRAMA("drama", "YoMiTsu Drama", "prefs_drama", MediaDomain.DRAMA),
	TRACKING("tracking", "YoMiTsu Tracking", "prefs_tracking", null),
	;

	companion object {
		fun fromId(id: String?): PanelKind =
			entries.firstOrNull { it.id == id } ?: COMIC

		fun fromDomain(domain: MediaDomain): PanelKind =
			entries.firstOrNull { it.mediaDomain == domain } ?: COMIC
	}
}

/**
 * Isolated per-portal preferences backed by separate SharedPreferences files
 * (`prefs_comic`, `prefs_novel`, `prefs_anime`, `prefs_donghua`, `prefs_drama`, `prefs_tracking`).
 * Modifying settings inside one portal never mutates another portal's configuration.
 */
@Singleton
class PanelSettingsDelegate @Inject constructor(
	@ApplicationContext private val context: Context,
) {
	private val storeCache = mutableMapOf<PanelKind, SharedPreferences>()

	fun prefsFor(panel: PanelKind): SharedPreferences =
		synchronized(storeCache) {
			storeCache.getOrPut(panel) {
				context.getSharedPreferences(panel.prefsName, Context.MODE_PRIVATE)
			}
		}

	fun getString(panel: PanelKind, key: String, default: String): String =
		prefsFor(panel).getString(key, default) ?: default

	fun putString(panel: PanelKind, key: String, value: String) =
		prefsFor(panel).edit { putString(key, value) }

	fun getBoolean(panel: PanelKind, key: String, default: Boolean): Boolean =
		prefsFor(panel).getBoolean(key, default)

	fun putBoolean(panel: PanelKind, key: String, value: Boolean) =
		prefsFor(panel).edit { putBoolean(key, value) }

	fun getInt(panel: PanelKind, key: String, default: Int): Int =
		prefsFor(panel).getInt(key, default)

	fun putInt(panel: PanelKind, key: String, value: Int) =
		prefsFor(panel).edit { putInt(key, value) }

	fun getFloat(panel: PanelKind, key: String, default: Float): Float =
		prefsFor(panel).getFloat(key, default)

	fun putFloat(panel: PanelKind, key: String, value: Float) =
		prefsFor(panel).edit { putFloat(key, value) }

	fun isComic18PlusFilterEnabled(): Boolean =
		getBoolean(PanelKind.COMIC, KEY_COMIC_SHOW_18_PLUS, false)

	fun setComic18PlusFilterEnabled(enabled: Boolean) =
		putBoolean(PanelKind.COMIC, KEY_COMIC_SHOW_18_PLUS, enabled)

	companion object {
		// Comic keys
		const val KEY_COMIC_SHOW_18_PLUS = "comic_show_18_plus"
		const val KEY_COMIC_READER_MODE = "comic_reader_mode"
		const val KEY_COMIC_TWO_PAGE_LANDSCAPE = "comic_two_page_landscape"
		const val KEY_COMIC_COLOR_CORRECTION = "comic_color_correction"
		const val KEY_COMIC_CBZ_OFFLINE = "comic_cbz_offline"

		// Novel keys
		const val KEY_NOVEL_FONT_FAMILY = "novel_font_family"
		const val KEY_NOVEL_FONT_SIZE = "novel_font_size"
		const val KEY_NOVEL_LINE_SPACING = "novel_line_spacing"
		const val KEY_NOVEL_THEME = "novel_theme"
		const val KEY_NOVEL_TTS_VOICE = "novel_tts_voice"
		const val KEY_NOVEL_TTS_SPEED = "novel_tts_speed"

		// Video (Anime / Donghua / Drama) keys
		const val KEY_VIDEO_DEFAULT_QUALITY = "video_default_quality"
		const val KEY_VIDEO_SUBTITLE_LANG = "video_subtitle_lang"
		const val KEY_VIDEO_SUBTITLE_STYLE = "video_subtitle_style"
		const val KEY_VIDEO_GESTURES = "video_gestures"
		const val KEY_VIDEO_DOWNLOAD_FOLDER = "video_download_folder"

		// Tracking keys
		const val KEY_TRACK_AUTO_SYNC = "track_auto_sync"
		const val KEY_TRACK_ANILIST = "track_anilist_enabled"
		const val KEY_TRACK_MAL = "track_mal_enabled"
		const val KEY_TRACK_KITSU = "track_kitsu_enabled"
		const val KEY_TRACK_SHIKIMORI = "track_shikimori_enabled"
	}
}
