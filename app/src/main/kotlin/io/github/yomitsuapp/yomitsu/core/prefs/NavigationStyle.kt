package io.github.yomitsuapp.yomitsu.core.prefs

enum class NavigationStyle(val label: String) {
	FLOATING_CAPSULE("Floating Capsule"),
	STICKY_BOTTOM("Sticky Bottom Bar"),
	AUTO_HIDE_SCROLL("Auto-Hide on Scroll"),
	TRANSLUCENT_FROSTED("Translucent Frosted"),
	;

	val usesComposeDock: Boolean
		get() = this != STICKY_BOTTOM

	val autoHidesOnScroll: Boolean
		get() = this == AUTO_HIDE_SCROLL

	val isTranslucent: Boolean
		get() = this == TRANSLUCENT_FROSTED

	companion object {
		fun fromName(name: String?): NavigationStyle =
			entries.firstOrNull { it.name == name } ?: FLOATING_CAPSULE
	}
}
