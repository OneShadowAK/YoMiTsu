package io.github.yomitsuapp.yomitsu.core.ui.widgets

import android.content.res.ColorStateList
import android.graphics.Color
import androidx.core.graphics.ColorUtils
import com.google.android.material.chip.Chip

/**
 * Applies YoMiTsu v5.0.0 "Midnight Neko" dark-purple & neon-lavender illustrated glowing pill styling
 * across all genre, category, domain, and sort filters.
 */
object GlowingPillStyle {

	private val palette = intArrayOf(
		Color.parseColor("#8B5CF6"), // neon purple primary
		Color.parseColor("#C4A7E7"), // soft lavender secondary
		Color.parseColor("#F472B6"), // sakura blossom highlight
		Color.parseColor("#A78BFA"), // violet
		Color.parseColor("#38BDF8"), // cyan accent
	)

	fun applyToChip(chip: Chip, label: String, isChecked: Boolean) {
		val normalized = label.trim().lowercase()
		val accent = when {
			normalized == "all" || normalized == "popular" || normalized == "latest" || normalized == "oldest" ->
				Color.parseColor("#8B5CF6")
			normalized.contains("18+") || normalized.contains("nsfw") || normalized.contains("romance") ->
				Color.parseColor("#F472B6")
			normalized.contains("general") || normalized.contains("fantasy") || normalized.contains("cultiv") ->
				Color.parseColor("#C4A7E7")
			normalized.contains("action") || normalized.contains("martial") ->
				Color.parseColor("#A78BFA")
			normalized.contains("drama") || normalized.contains("sci") || normalized.contains("mystery") ->
				Color.parseColor("#38BDF8")
			else -> palette[kotlin.math.abs(normalized.hashCode()) % palette.size]
		}
		val bgColor = if (isChecked) {
			ColorUtils.setAlphaComponent(accent, 82)
		} else {
			ColorUtils.blendARGB(Color.parseColor("#161324"), accent, 0.14f)
		}
		val strokeColor = if (isChecked) {
			accent
		} else {
			ColorUtils.setAlphaComponent(accent, 118)
		}
		chip.chipBackgroundColor = ColorStateList.valueOf(bgColor)
		chip.chipStrokeColor = ColorStateList.valueOf(strokeColor)
		chip.chipStrokeWidth = chip.resources.displayMetrics.density * (if (isChecked) 1.5f else 1f)
		chip.chipCornerRadius = chip.resources.displayMetrics.density * 16f
		chip.setTextColor(if (isChecked) Color.WHITE else ColorUtils.blendARGB(accent, Color.WHITE, 0.62f))
	}
}
