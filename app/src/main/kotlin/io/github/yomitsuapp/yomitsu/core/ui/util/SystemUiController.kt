package io.github.yomitsuapp.yomitsu.core.ui.util

import android.view.Window
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat

/**
 * Unified immersive system-bar controller powered by [WindowInsetsControllerCompat]
 * across all supported Android API levels (23–37).
 */
class SystemUiController(
	private val window: Window,
) {
	private val controller: WindowInsetsControllerCompat
		get() = WindowCompat.getInsetsController(window, window.decorView)

	fun setSystemUiVisible(value: Boolean) {
		val insetsController = controller
		if (value) {
			insetsController.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
			insetsController.show(WindowInsetsCompat.Type.systemBars())
		} else {
			insetsController.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
			insetsController.hide(WindowInsetsCompat.Type.systemBars())
		}
	}

	companion object {
		operator fun invoke(window: Window): SystemUiController = SystemUiController(window)
	}
}
