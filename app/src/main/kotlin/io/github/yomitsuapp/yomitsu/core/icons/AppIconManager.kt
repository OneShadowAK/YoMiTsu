package io.github.yomitsuapp.yomitsu.core.icons

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.core.content.edit
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Manages YoMiTsu's selectable black-cat launcher icon collection via Android `<activity-alias>`.
 * Selection is strictly persisted in SharedPreferences until the user explicitly changes it.
 */
@Singleton
class AppIconManager @Inject constructor(
	@ApplicationContext private val context: Context,
) {
	private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

	private val _activeIcon = MutableStateFlow(AppIconCatalog.findById(prefs.getString(KEY_ACTIVE_ICON, null)))
	val activeIcon: StateFlow<AppIconEntry> = _activeIcon.asStateFlow()

	private val _favorites = MutableStateFlow(loadFavorites())
	val favorites: StateFlow<Set<String>> = _favorites.asStateFlow()

	private val _recentIds = MutableStateFlow(loadRecents())
	val recentIds: StateFlow<List<String>> = _recentIds.asStateFlow()

	fun getCurrentIcon(): AppIconEntry = _activeIcon.value

	/**
	 * Applies [entry] strictly and persists it. Updates PackageManager aliases with [PackageManager.DONT_KILL_APP]
	 * so the user's current session stays intact and at least one launcher alias always remains enabled.
	 */
	fun selectIcon(entry: AppIconEntry): Boolean {
		val pm = context.packageManager
		val pkg = context.packageName
		val targetComponent = ComponentName(pkg, "${AppIconCatalog.ALIAS_PACKAGE_PREFIX}${entry.aliasSuffix}")
		return runCatching {
			// Enable the target alias FIRST so there is never a moment with zero enabled launchers.
			pm.setComponentEnabledSetting(
				targetComponent,
				PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
				PackageManager.DONT_KILL_APP,
			)
			for (other in AppIconCatalog.entries) {
				if (other.id == entry.id) continue
				val comp = ComponentName(pkg, "${AppIconCatalog.ALIAS_PACKAGE_PREFIX}${other.aliasSuffix}")
				val state = pm.getComponentEnabledSetting(comp)
				val shouldDisable = state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
					(other.isDefault && state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
				if (shouldDisable) {
					pm.setComponentEnabledSetting(
						comp,
						PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
						PackageManager.DONT_KILL_APP,
					)
				}
			}
			val recents = (listOf(entry.id) + _recentIds.value.filterNot { it == entry.id }).take(MAX_RECENTS)
			prefs.edit {
				putString(KEY_ACTIVE_ICON, entry.id)
				putString(KEY_RECENTS, recents.joinToString(","))
			}
			_activeIcon.value = entry
			_recentIds.value = recents
			true
		}.getOrDefault(false)
	}

	fun toggleFavorite(iconId: String) {
		val next = _favorites.value.toMutableSet()
		if (!next.add(iconId)) next.remove(iconId)
		prefs.edit { putStringSet(KEY_FAVORITES, next) }
		_favorites.value = next
	}

	private fun loadFavorites(): Set<String> =
		prefs.getStringSet(KEY_FAVORITES, null)?.toSet().orEmpty()

	private fun loadRecents(): List<String> =
		prefs.getString(KEY_RECENTS, null)
			?.split(',')
			?.filter { it.isNotBlank() }
			.orEmpty()

	companion object {
		const val PREFS_NAME = "yomitsu_app_icon_prefs"
		const val KEY_ACTIVE_ICON = "active_icon_id"
		private const val KEY_FAVORITES = "favorite_icon_ids"
		private const val KEY_RECENTS = "recent_icon_ids"
		private const val MAX_RECENTS = 12
	}
}
