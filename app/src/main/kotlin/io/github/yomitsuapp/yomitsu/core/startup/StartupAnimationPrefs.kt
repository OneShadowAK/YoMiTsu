package io.github.yomitsuapp.yomitsu.core.startup

import android.content.Context
import android.os.PowerManager
import androidx.core.content.edit
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.Calendar
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.random.Random

enum class StartupPersistenceMode(val label: String) {
	FIXED("Fixed"),
	PAIRED("Paired"),
	RANDOM("Random"),
	FAVORITES("Favorites"),
	DAILY("Daily"),
	SEASONAL("Seasonal"),
	MINIMAL("Minimal"),
	OFF("Off"),
}

data class StartupAnimationConfig(
	val selectedAnimationId: String = StartupAnimationCatalog.defaultAnimation.id,
	val persistenceMode: StartupPersistenceMode = StartupPersistenceMode.FIXED,
	val pairWithIcon: Boolean = true,
	val speedMultiplier: Float = 1.0f,
	val showTitleTagline: Boolean = true,
	val showPurpleGlow: Boolean = true,
	val showParticles: Boolean = true,
	val playChime: Boolean = false,
	val coldStartOnly: Boolean = true,
	val reduceMotion: Boolean = false,
	val autoDisableBatterySaver: Boolean = true,
	val favoriteIds: Set<String> = emptySet(),
)

@Singleton
class StartupAnimationPrefs @Inject constructor(
	@ApplicationContext private val context: Context,
) {
	private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

	private val _config = MutableStateFlow(readConfig())
	val config: StateFlow<StartupAnimationConfig> = _config.asStateFlow()

	private var playedThisProcess = false

	private fun readConfig(): StartupAnimationConfig {
		val modeName = prefs.getString(KEY_MODE, StartupPersistenceMode.FIXED.name)
		val mode = StartupPersistenceMode.entries.firstOrNull { it.name == modeName } ?: StartupPersistenceMode.FIXED
		return StartupAnimationConfig(
			selectedAnimationId = prefs.getString(KEY_SELECTED_ID, StartupAnimationCatalog.defaultAnimation.id)
				?: StartupAnimationCatalog.defaultAnimation.id,
			persistenceMode = mode,
			pairWithIcon = prefs.getBoolean(KEY_PAIR_WITH_ICON, true),
			speedMultiplier = prefs.getFloat(KEY_SPEED, 1.0f).coerceIn(0.5f, 2.0f),
			showTitleTagline = prefs.getBoolean(KEY_SHOW_TITLE, true),
			showPurpleGlow = prefs.getBoolean(KEY_SHOW_GLOW, true),
			showParticles = prefs.getBoolean(KEY_SHOW_PARTICLES, true),
			playChime = prefs.getBoolean(KEY_PLAY_CHIME, false),
			coldStartOnly = prefs.getBoolean(KEY_COLD_START_ONLY, true),
			reduceMotion = prefs.getBoolean(KEY_REDUCE_MOTION, false),
			autoDisableBatterySaver = prefs.getBoolean(KEY_BATTERY_SAVER_OFF, true),
			favoriteIds = prefs.getStringSet(KEY_FAVORITES, null)?.toSet().orEmpty(),
		)
	}

	private fun update(block: StartupAnimationConfig.() -> StartupAnimationConfig) {
		val next = _config.value.block()
		prefs.edit {
			putString(KEY_SELECTED_ID, next.selectedAnimationId)
			putString(KEY_MODE, next.persistenceMode.name)
			putBoolean(KEY_PAIR_WITH_ICON, next.pairWithIcon)
			putFloat(KEY_SPEED, next.speedMultiplier)
			putBoolean(KEY_SHOW_TITLE, next.showTitleTagline)
			putBoolean(KEY_SHOW_GLOW, next.showPurpleGlow)
			putBoolean(KEY_SHOW_PARTICLES, next.showParticles)
			putBoolean(KEY_PLAY_CHIME, next.playChime)
			putBoolean(KEY_COLD_START_ONLY, next.coldStartOnly)
			putBoolean(KEY_REDUCE_MOTION, next.reduceMotion)
			putBoolean(KEY_BATTERY_SAVER_OFF, next.autoDisableBatterySaver)
			putStringSet(KEY_FAVORITES, next.favoriteIds)
		}
		_config.value = next
	}

	fun setSelectedAnimation(id: String) = update { copy(selectedAnimationId = id) }
	fun setPersistenceMode(mode: StartupPersistenceMode) = update { copy(persistenceMode = mode) }
	fun setPairWithIcon(enabled: Boolean) = update { copy(pairWithIcon = enabled) }
	fun setSpeed(multiplier: Float) = update { copy(speedMultiplier = multiplier.coerceIn(0.5f, 2.0f)) }
	fun setShowTitleTagline(show: Boolean) = update { copy(showTitleTagline = show) }
	fun setShowPurpleGlow(show: Boolean) = update { copy(showPurpleGlow = show) }
	fun setShowParticles(show: Boolean) = update { copy(showParticles = show) }
	fun setPlayChime(play: Boolean) = update { copy(playChime = play) }
	fun setColdStartOnly(only: Boolean) = update { copy(coldStartOnly = only) }
	fun setReduceMotion(reduce: Boolean) = update { copy(reduceMotion = reduce) }
	fun setAutoDisableBatterySaver(disable: Boolean) = update { copy(autoDisableBatterySaver = disable) }

	fun toggleFavorite(id: String) = update {
		val next = favoriteIds.toMutableSet()
		if (!next.add(id)) next.remove(id)
		copy(favoriteIds = next)
	}

	fun resolveForLaunch(isFreshCreate: Boolean, pairedIconAnimationId: String): StartupAnimationEntry? {
		val cfg = _config.value
		if (cfg.persistenceMode == StartupPersistenceMode.OFF) return null
		if (cfg.coldStartOnly && (!isFreshCreate || playedThisProcess)) return null
		if (cfg.autoDisableBatterySaver) {
			val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
			if (pm?.isPowerSaveMode == true) return null
		}
		playedThisProcess = true
		val all = StartupAnimationCatalog.entries
		return when (cfg.persistenceMode) {
			StartupPersistenceMode.FIXED -> StartupAnimationCatalog.findById(cfg.selectedAnimationId)
			StartupPersistenceMode.PAIRED -> StartupAnimationCatalog.findById(
				if (cfg.pairWithIcon) pairedIconAnimationId else cfg.selectedAnimationId,
			)
			StartupPersistenceMode.RANDOM -> all[Random.nextInt(all.size)]
			StartupPersistenceMode.FAVORITES -> {
				val favs = all.filter { it.id in cfg.favoriteIds }
				if (favs.isNotEmpty()) favs[Random.nextInt(favs.size)]
				else StartupAnimationCatalog.findById(cfg.selectedAnimationId)
			}
			StartupPersistenceMode.DAILY -> {
				val day = Calendar.getInstance().get(Calendar.DAY_OF_YEAR)
				all[day % all.size]
			}
			StartupPersistenceMode.SEASONAL -> {
				val month = Calendar.getInstance().get(Calendar.MONTH)
				when (month) {
					Calendar.MARCH, Calendar.APRIL, Calendar.MAY -> StartupAnimationCatalog.findById("sakura_night")
					Calendar.JUNE, Calendar.JULY, Calendar.AUGUST -> StartupAnimationCatalog.findById("story_universe")
					Calendar.SEPTEMBER, Calendar.OCTOBER, Calendar.NOVEMBER -> StartupAnimationCatalog.findById("cozy_kotatsu")
					else -> StartupAnimationCatalog.findById("moonlight_dream")
				}
			}
			StartupPersistenceMode.MINIMAL -> StartupAnimationCatalog.findById("neon_neko")
			StartupPersistenceMode.OFF -> null
		}
	}

	companion object {
		const val PREFS_NAME = "yomitsu_startup_anim_prefs"
		private const val KEY_SELECTED_ID = "selected_anim_id"
		private const val KEY_MODE = "persistence_mode"
		private const val KEY_PAIR_WITH_ICON = "pair_with_icon"
		private const val KEY_SPEED = "speed_multiplier"
		private const val KEY_SHOW_TITLE = "show_title_tagline"
		private const val KEY_SHOW_GLOW = "show_purple_glow"
		private const val KEY_SHOW_PARTICLES = "show_particles"
		private const val KEY_PLAY_CHIME = "play_chime"
		private const val KEY_COLD_START_ONLY = "cold_start_only"
		private const val KEY_REDUCE_MOTION = "reduce_motion"
		private const val KEY_BATTERY_SAVER_OFF = "battery_saver_off"
		private const val KEY_FAVORITES = "favorite_anim_ids"
	}
}
