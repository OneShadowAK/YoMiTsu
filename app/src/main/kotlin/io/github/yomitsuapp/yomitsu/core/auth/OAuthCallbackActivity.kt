package io.github.yomitsuapp.yomitsu.core.auth

import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

/**
 * Receives `yomitsu://auth/callback` redirects from Chrome Custom Tabs OAuth flows.
 */
@AndroidEntryPoint
class OAuthCallbackActivity : AppCompatActivity() {

	@Inject
	lateinit var oauthManager: OAuthManager

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		handleIntent(intent)
	}

	override fun onNewIntent(intent: Intent) {
		super.onNewIntent(intent)
		handleIntent(intent)
	}

	private fun handleIntent(intent: Intent?) {
		val data = intent?.data
		if (data != null && oauthManager.handleCallback(data)) {
			Toast.makeText(this, "Signed in successfully", Toast.LENGTH_SHORT).show()
		} else {
			Toast.makeText(
				this,
				oauthManager.lastError.value ?: "OAuth sign-in failed",
				Toast.LENGTH_LONG,
			).show()
		}
		finish()
	}
}
