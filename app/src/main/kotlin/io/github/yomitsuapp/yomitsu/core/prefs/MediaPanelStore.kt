package io.github.yomitsuapp.yomitsu.core.prefs

import android.content.Context
import androidx.core.content.edit
import dagger.hilt.android.qualifiers.ApplicationContext
import io.github.yomitsuapp.parsers.model.MediaDomain
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Shared persisted selection for the 5-panel switcher (`Comics`, `Novels`, `Anime`, `Donghua`, `Dramas`)
 * across Explore, Library, and History.
 */
@Singleton
class MediaPanelStore @Inject constructor(
	@ApplicationContext context: Context,
) {
	private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

	private val _activeDomain = MutableStateFlow(loadDomain(KEY_ACTIVE_DOMAIN))
	val activeDomain: StateFlow<MediaDomain> = _activeDomain.asStateFlow()

	fun select(domain: MediaDomain) {
		if (_activeDomain.value == domain) return
		_activeDomain.value = domain
		prefs.edit { putString(KEY_ACTIVE_DOMAIN, domain.name) }
	}

	private fun loadDomain(key: String): MediaDomain {
		val raw = prefs.getString(key, null) ?: return MediaDomain.COMIC
		return MediaDomain.entries.firstOrNull { it.name == raw } ?: MediaDomain.COMIC
	}

	companion object {
		private const val PREFS_NAME = "yomitsu_panel_prefs"
		private const val KEY_ACTIVE_DOMAIN = "active_media_domain"
	}
}
