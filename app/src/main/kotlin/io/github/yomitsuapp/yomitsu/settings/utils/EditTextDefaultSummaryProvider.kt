package io.github.yomitsuapp.yomitsu.settings.utils

import androidx.preference.EditTextPreference
import androidx.preference.Preference
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.parsers.util.ifNullOrEmpty

class EditTextDefaultSummaryProvider(
	private val defaultValue: String,
) : Preference.SummaryProvider<EditTextPreference> {

	override fun provideSummary(
		preference: EditTextPreference,
	): CharSequence = preference.text.ifNullOrEmpty {
		preference.context.getString(R.string.default_s, defaultValue)
	}
}
