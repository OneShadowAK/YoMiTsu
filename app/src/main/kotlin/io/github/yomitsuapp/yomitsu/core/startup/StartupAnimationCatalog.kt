package io.github.yomitsuapp.yomitsu.core.startup

import androidx.annotation.DrawableRes
import io.github.yomitsuapp.yomitsu.R

data class StartupAnimationEntry(
	val id: String,
	val title: String,
	val subtitle: String,
	val baseDurationMs: Int,
	val accentHex: Long,
	val secondaryHex: Long,
	@DrawableRes val previewIconRes: Int,
	val isLightweight: Boolean = false,
)

object StartupAnimationCatalog {

	val entries: List<StartupAnimationEntry> = listOf(
		StartupAnimationEntry(
			id = "digital_neko",
			title = "Digital Neko",
			subtitle = "Laptop opens with glowing purple screen",
			baseDurationMs = 1150,
			accentHex = 0xFF8B5CF6,
			secondaryHex = 0xFFC4A7E7,
			previewIconRes = R.drawable.ic_neko_digital_neko,
		),
		StartupAnimationEntry(
			id = "midnight_reader",
			title = "Midnight Reader",
			subtitle = "Glowing book opens as pages flutter",
			baseDurationMs = 1150,
			accentHex = 0xFFA78BFA,
			secondaryHex = 0xFFF472B6,
			previewIconRes = R.drawable.ic_neko_midnight_reader,
		),
		StartupAnimationEntry(
			id = "pocket_neko",
			title = "Pocket Neko",
			subtitle = "Cat taps phone to ignite YoMiTsu",
			baseDurationMs = 1000,
			accentHex = 0xFF8B5CF6,
			secondaryHex = 0xFF38BDF8,
			previewIconRes = R.drawable.ic_neko_pocket_neko,
		),
		StartupAnimationEntry(
			id = "tablet_companion",
			title = "Tablet Companion",
			subtitle = "Soft swipe reveals glowing crest",
			baseDurationMs = 1050,
			accentHex = 0xFFC4A7E7,
			secondaryHex = 0xFF8B5CF6,
			previewIconRes = R.drawable.ic_neko_tablet_companion,
		),
		StartupAnimationEntry(
			id = "cinematic_neko",
			title = "Cinematic Neko",
			subtitle = "Retro TV powers on & play pulses",
			baseDurationMs = 1150,
			accentHex = 0xFF7C3AED,
			secondaryHex = 0xFFF472B6,
			previewIconRes = R.drawable.ic_neko_cinematic_neko,
		),
		StartupAnimationEntry(
			id = "moonlight_dream",
			title = "Moonlight Dream",
			subtitle = "Crescent moon glows & tail sways",
			baseDurationMs = 1200,
			accentHex = 0xFFC4A7E7,
			secondaryHex = 0xFFFDE68A,
			previewIconRes = R.drawable.ic_neko_moonlight_dream,
		),
		StartupAnimationEntry(
			id = "neon_neko",
			title = "Neon Neko",
			subtitle = "Fast neon cat-ear trace (0.8s)",
			baseDurationMs = 800,
			accentHex = 0xFF8B5CF6,
			secondaryHex = 0xFFEC4899,
			previewIconRes = R.drawable.ic_neko_neon_neko,
			isLightweight = true,
		),
		StartupAnimationEntry(
			id = "sakura_night",
			title = "Sakura Night",
			subtitle = "Petals drift across midnight sky",
			baseDurationMs = 1200,
			accentHex = 0xFFF472B6,
			secondaryHex = 0xFFC4A7E7,
			previewIconRes = R.drawable.ic_neko_sakura_crescent,
		),
		StartupAnimationEntry(
			id = "portal_neko",
			title = "Portal Neko",
			subtitle = "Swirling purple portal opens wide",
			baseDurationMs = 1100,
			accentHex = 0xFF9333EA,
			secondaryHex = 0xFFC4A7E7,
			previewIconRes = R.drawable.ic_neko_portal_neko,
		),
		StartupAnimationEntry(
			id = "story_universe",
			title = "Story Universe",
			subtitle = "Books, stars & play glyphs orbit",
			baseDurationMs = 1250,
			accentHex = 0xFF8B5CF6,
			secondaryHex = 0xFF34D399,
			previewIconRes = R.drawable.ic_neko_library_neko,
		),
		StartupAnimationEntry(
			id = "cozy_kotatsu",
			title = "Cozy Kotatsu",
			subtitle = "Lantern warms a sleeping neko",
			baseDurationMs = 1150,
			accentHex = 0xFFF59E0B,
			secondaryHex = 0xFF8B5CF6,
			previewIconRes = R.drawable.ic_neko_window_neko,
		),
		StartupAnimationEntry(
			id = "purple_paw",
			title = "Purple Paw",
			subtitle = "Neon paw prints step into YoMiTsu",
			baseDurationMs = 1000,
			accentHex = 0xFFA855F7,
			secondaryHex = 0xFFF472B6,
			previewIconRes = R.drawable.ic_neko_yomitsu_crest,
			isLightweight = true,
		),
	)

	val defaultAnimation: StartupAnimationEntry = entries.first()

	fun findById(id: String?): StartupAnimationEntry =
		entries.firstOrNull { it.id == id } ?: defaultAnimation
}
