package io.github.yomitsuapp.yomitsu.core.ui.widgets

import android.content.res.ColorStateList
import android.graphics.Color
import androidx.core.graphics.ColorUtils
import com.google.android.material.chip.Chip

/**
 * Applies AnimeXin-style illustrated glowing pill styling (`All` = cyan glow, genre pills = warm gold/emerald/violet/rose glass tints).
 */
object GlowingPillStyle {

	private val palette = intArrayOf(
		Color.parseColor("#F59E0B"), // gold
		Color.parseColor("#34D399"), // emerald
		Color.parseColor("#A78BFA"), // violet
		Color.parseColor("#38BDF8"), // cyan
		Color.parseColor("#FB7185"), // rose
	)

	fun applyToChip(chip: Chip, label: String, isChecked: Boolean) {
		val normalized = label.trim().lowercase()
		val isAllOrPopular = normalized == "all" || normalized == "popular" || normalized == "latest" || normalized == "oldest"
		val accent = when {
			normalized == "all" -> Color.parseColor("#38BDF8")
			isAllOrPopular && isChecked -> Color.parseColor("#38BDF8")
			normalized.contains("action") || normalized.contains("martial") -> Color.parseColor("#F59E0B")
			normalized.contains("fantasy") || normalized.contains("xianxia") || normalized.contains("cultiv") -> Color.parseColor("#34D399")
			normalized.contains("romance") || normalized.contains("drama") -> Color.parseColor("#FB7185")
			normalized.contains("magic") || normalized.contains("mystery") || normalized.contains("sci") -> Color.parseColor("#A78BFA")
			else -> palette[Math.abs(normalized.hashCode()) % palette.size]
		}
		val bgColor = if (isChecked) {
			ColorUtils.setAlphaComponent(accent, 64)
		} else {
			ColorUtils.setAlphaComponent(accent, 22)
		}
		val strokeColor = if (isChecked) {
			accent
		} else {
			ColorUtils.setAlphaComponent(accent, 115)
		}
		chip.chipBackgroundColor = ColorStateList.valueOf(bgColor)
		chip.chipStrokeColor = ColorStateList.valueOf(strokeColor)
		chip.chipStrokeWidth = chip.resources.displayMetrics.density * (if (isChecked) 1.5f else 1f)
		chip.chipCornerRadius = chip.resources.displayMetrics.density * 14f
		chip.setTextColor(if (isChecked) Color.WHITE else ColorUtils.blendARGB(accent, Color.WHITE, 0.55f))
	}
}
