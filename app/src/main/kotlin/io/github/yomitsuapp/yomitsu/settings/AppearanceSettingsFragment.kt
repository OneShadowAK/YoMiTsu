package io.github.yomitsuapp.yomitsu.settings

import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import androidx.appcompat.app.AppCompatDelegate
import androidx.preference.ListPreference
import androidx.preference.MultiSelectListPreference
import androidx.preference.Preference
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.os.AppShortcutManager
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.yomitsu.core.prefs.CoverBackgroundStyle
import io.github.yomitsuapp.yomitsu.core.prefs.ListMode
import io.github.yomitsuapp.yomitsu.core.prefs.ProgressIndicatorMode
import io.github.yomitsuapp.yomitsu.core.prefs.SearchSuggestionType
import io.github.yomitsuapp.yomitsu.core.ui.BasePreferenceFragment
import io.github.yomitsuapp.yomitsu.core.ui.util.ActivityRecreationHandle
import io.github.yomitsuapp.yomitsu.core.util.LocaleComparator
import io.github.yomitsuapp.yomitsu.core.util.ext.getLocalesConfig
import io.github.yomitsuapp.yomitsu.core.util.ext.postDelayed
import io.github.yomitsuapp.yomitsu.core.util.ext.setDefaultValueCompat
import io.github.yomitsuapp.yomitsu.core.util.ext.sortedWithSafe
import io.github.yomitsuapp.yomitsu.core.util.ext.toList
import io.github.yomitsuapp.parsers.util.mapToSet
import io.github.yomitsuapp.parsers.util.names
import io.github.yomitsuapp.parsers.util.toTitleCase
import io.github.yomitsuapp.yomitsu.core.icons.AppIconManager
import io.github.yomitsuapp.yomitsu.core.prefs.NavigationStyle
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationCatalog
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationPrefs
import io.github.yomitsuapp.yomitsu.settings.utils.ActivityListPreference
import io.github.yomitsuapp.yomitsu.settings.utils.MultiSummaryProvider
import io.github.yomitsuapp.yomitsu.settings.utils.PercentSummaryProvider
import io.github.yomitsuapp.yomitsu.settings.utils.SliderPreference
import javax.inject.Inject

@AndroidEntryPoint
class AppearanceSettingsFragment :
    BasePreferenceFragment(R.string.appearance),
    SharedPreferences.OnSharedPreferenceChangeListener {

    @Inject
    lateinit var activityRecreationHandle: ActivityRecreationHandle

	@Inject
	lateinit var appShortcutManager: AppShortcutManager

	@Inject
	lateinit var appIconManager: AppIconManager

	@Inject
	lateinit var startupAnimationPrefs: StartupAnimationPrefs

    override fun onCreatePreferences(savedInstanceState: Bundle?, rootKey: String?) {
        addPreferencesFromResource(R.xml.pref_appearance)
        findPreference<SliderPreference>(AppSettings.KEY_GRID_SIZE)?.summaryProvider = PercentSummaryProvider()
        findPreference<SliderPreference>(AppSettings.KEY_COVER_BG_BLUR)?.summaryProvider = PercentSummaryProvider()
        findPreference<SliderPreference>(AppSettings.KEY_COVER_BG_BRIGHTNESS)?.summaryProvider = PercentSummaryProvider()
        findPreference<ListPreference>(AppSettings.KEY_COVER_BG_STYLE)?.run {
            entryValues = CoverBackgroundStyle.entries.names()
            setDefaultValueCompat(CoverBackgroundStyle.BALANCED_BLEED.name)
        }
        updateCoverBackgroundDependencies()
        findPreference<ListPreference>(AppSettings.KEY_LIST_MODE)?.run {
            entryValues = ListMode.entries.names()
            setDefaultValueCompat(ListMode.GRID.name)
        }
        findPreference<ListPreference>(AppSettings.KEY_PROGRESS_INDICATORS)?.run {
            entryValues = ProgressIndicatorMode.entries.names()
            setDefaultValueCompat(ProgressIndicatorMode.PERCENT_READ.name)
        }
        findPreference<ActivityListPreference>(AppSettings.KEY_APP_LOCALE)?.run {
            initLocalePicker(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                activityIntent = Intent(
                    Settings.ACTION_APP_LOCALE_SETTINGS,
                    Uri.fromParts("package", context.packageName, null),
                )
            }
            summaryProvider = Preference.SummaryProvider<ActivityListPreference> {
                val locale = AppCompatDelegate.getApplicationLocales().get(0)
                locale?.getDisplayName(locale)?.toTitleCase(locale) ?: getString(R.string.follow_system)
            }
            setDefaultValueCompat("")
        }
        findPreference<MultiSelectListPreference>(AppSettings.KEY_MANGA_LIST_BADGES)?.run {
            summaryProvider = MultiSummaryProvider(R.string.none)
        }
        findPreference<Preference>(AppSettings.KEY_SHORTCUTS)?.isVisible =
            appShortcutManager.isDynamicShortcutsAvailable()
        findPreference<MultiSelectListPreference>(AppSettings.KEY_SEARCH_SUGGESTION_TYPES)?.let { pref ->
            pref.entryValues = SearchSuggestionType.entries.names()
            pref.entries = SearchSuggestionType.entries.map { pref.context.getString(it.titleResId) }.toTypedArray()
            pref.summaryProvider = MultiSummaryProvider(R.string.none)
            pref.values = settings.searchSuggestionTypes.mapToSet { it.name }
        }
        findPreference<ListPreference>(AppSettings.KEY_NAV_STYLE)?.run {
            entries = NavigationStyle.entries.map { it.label }.toTypedArray()
            entryValues = NavigationStyle.entries.names()
            setDefaultValueCompat(NavigationStyle.FLOATING_CAPSULE.name)
            value = settings.navigationStyle.name
        }
        findPreference<Preference>(AppSettings.KEY_APP_ICON_STUDIO)?.summary =
            "Active: ${appIconManager.getCurrentIcon().title} • 37 black-cat icons"
        findPreference<Preference>(AppSettings.KEY_STARTUP_ANIM_STUDIO)?.let { pref ->
            val cfg = startupAnimationPrefs.config.value
            val anim = StartupAnimationCatalog.findById(cfg.selectedAnimationId)
            pref.summary = "${anim.title} • ${cfg.persistenceMode.label} • ${cfg.speedMultiplier}x"
        }
        bindNavSummary()
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
        settings.subscribe(this)
    }

    override fun onDestroyView() {
        settings.unsubscribe(this)
        super.onDestroyView()
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences?, key: String?) {
        when (key) {
            AppSettings.KEY_THEME -> {
                AppCompatDelegate.setDefaultNightMode(settings.theme)
            }

            AppSettings.KEY_COLOR_THEME,
            AppSettings.KEY_THEME_AMOLED,
                -> {
                postRestart()
            }

            AppSettings.KEY_APP_LOCALE -> {
                AppCompatDelegate.setApplicationLocales(settings.appLocales)
            }

            AppSettings.KEY_NAV_MAIN -> {
                findPreference<ListPreference>(AppSettings.KEY_NAV_STYLE)?.run {
            entries = NavigationStyle.entries.map { it.label }.toTypedArray()
            entryValues = NavigationStyle.entries.names()
            setDefaultValueCompat(NavigationStyle.FLOATING_CAPSULE.name)
            value = settings.navigationStyle.name
        }
        findPreference<Preference>(AppSettings.KEY_APP_ICON_STUDIO)?.summary =
            "Active: ${appIconManager.getCurrentIcon().title} • 37 black-cat icons"
        findPreference<Preference>(AppSettings.KEY_STARTUP_ANIM_STUDIO)?.let { pref ->
            val cfg = startupAnimationPrefs.config.value
            val anim = StartupAnimationCatalog.findById(cfg.selectedAnimationId)
            pref.summary = "${anim.title} • ${cfg.persistenceMode.label} • ${cfg.speedMultiplier}x"
        }
        bindNavSummary()
            }

            AppSettings.KEY_COVER_BG_STYLE -> {
                updateCoverBackgroundDependencies()
            }

            AppSettings.KEY_NAV_STYLE -> {
                val chosen = settings.navigationStyle
                settings.navigationStyle = chosen
                postRestart()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        findPreference<Preference>(AppSettings.KEY_APP_ICON_STUDIO)?.summary =
            "Active: ${appIconManager.getCurrentIcon().title} • 37 black-cat icons"
        findPreference<Preference>(AppSettings.KEY_STARTUP_ANIM_STUDIO)?.let { pref ->
            val cfg = startupAnimationPrefs.config.value
            val anim = StartupAnimationCatalog.findById(cfg.selectedAnimationId)
            pref.summary = "${anim.title} • ${cfg.persistenceMode.label} • ${cfg.speedMultiplier}x"
        }
    }

    private fun postRestart() {
        viewLifecycleOwner.lifecycle.postDelayed(400) {
            activityRecreationHandle.recreateAll()
        }
    }

    private fun initLocalePicker(preference: ListPreference) {
        val locales = preference.context.getLocalesConfig()
            .toList()
            .sortedWithSafe(LocaleComparator())
        preference.entries = Array(locales.size + 1) { i ->
            if (i == 0) {
                getString(R.string.follow_system)
            } else {
                val lc = locales[i - 1]
                lc.getDisplayName(lc).toTitleCase(lc)
            }
        }
        preference.entryValues = Array(locales.size + 1) { i ->
            if (i == 0) {
                ""
            } else {
                locales[i - 1].toLanguageTag()
            }
        }
    }

    private fun bindNavSummary() {
        val pref = findPreference<Preference>(AppSettings.KEY_NAV_MAIN) ?: return
        pref.summary = settings.mainNavItems.joinToString {
            getString(it.title)
        }
    }

    private fun updateCoverBackgroundDependencies() {
        val style = settings.coverBackgroundStyle
        val isEnabled = style != CoverBackgroundStyle.OFF
        val supportsBottomBleed = style == CoverBackgroundStyle.BALANCED_BLEED ||
            style == CoverBackgroundStyle.FRAMED_GLOW
        findPreference<Preference>(AppSettings.KEY_COVER_BG_BLUR)?.isEnabled = isEnabled
        findPreference<Preference>(AppSettings.KEY_COVER_BG_BRIGHTNESS)?.isEnabled = isEnabled
        findPreference<Preference>(AppSettings.KEY_COVER_BG_BOTTOM_BLEED)?.isEnabled = supportsBottomBleed
    }
}
