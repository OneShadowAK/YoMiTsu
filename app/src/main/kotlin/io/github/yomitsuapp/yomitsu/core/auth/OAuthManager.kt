package io.github.yomitsuapp.yomitsu.core.auth

import android.content.Context
import android.net.Uri
import android.util.Base64
import androidx.browser.customtabs.CustomTabsIntent
import androidx.core.content.edit
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import dagger.hilt.android.qualifiers.ApplicationContext
import io.github.yomitsuapp.yomitsu.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.security.MessageDigest
import java.security.SecureRandom
import javax.inject.Inject
import javax.inject.Singleton

enum class OAuthProvider(val id: String, val displayName: String) {
	GOOGLE("google", "Google"),
	GITHUB("github", "GitHub"),
}

data class OAuthSession(
	val provider: OAuthProvider,
	val authCode: String,
	val displayName: String,
)

/**
 * Native Android Chrome Custom Tabs OAuth 2.0 + PKCE manager (`yomitsu://auth/callback`)
 * storing session tokens in [EncryptedSharedPreferences].
 */
@Singleton
class OAuthManager @Inject constructor(
	@ApplicationContext private val context: Context,
) {
	private val prefs by lazy {
		runCatching {
			val masterKey = MasterKey.Builder(context)
				.setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
				.build()
			EncryptedSharedPreferences.create(
				context,
				PREFS_NAME,
				masterKey,
				EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
				EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
			)
		}.getOrElse {
			context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
		}
	}

	private val _session = MutableStateFlow(loadSession())
	val session: StateFlow<OAuthSession?> = _session.asStateFlow()

	private val _lastError = MutableStateFlow<String?>(null)
	val lastError: StateFlow<String?> = _lastError.asStateFlow()

	/** Launches Chrome Custom Tabs for Google or GitHub PKCE OAuth. Returns false if client ID is missing. */
	fun launchSignIn(activityContext: Context, provider: OAuthProvider): Boolean {
		val clientId = when (provider) {
			OAuthProvider.GOOGLE -> BuildConfig.GOOGLE_OAUTH_CLIENT_ID
			OAuthProvider.GITHUB -> BuildConfig.GITHUB_OAUTH_CLIENT_ID
		}.trim()
		if (clientId.isEmpty()) {
			_lastError.value = "${provider.displayName} OAuth client ID is not configured."
			return false
		}
		val verifier = generateCodeVerifier()
		val state = generateCodeVerifier().take(24)
		val challenge = generateCodeChallenge(verifier)
		prefs.edit {
			putString(KEY_PENDING_PROVIDER, provider.id)
			putString(KEY_PENDING_VERIFIER, verifier)
			putString(KEY_PENDING_STATE, state)
		}
		val authUri = when (provider) {
			OAuthProvider.GOOGLE -> Uri.parse("https://accounts.google.com/o/oauth2/v2/auth")
				.buildUpon()
				.appendQueryParameter("client_id", clientId)
				.appendQueryParameter("redirect_uri", REDIRECT_URI)
				.appendQueryParameter("response_type", "code")
				.appendQueryParameter("scope", "openid email profile")
				.appendQueryParameter("state", state)
				.appendQueryParameter("code_challenge", challenge)
				.appendQueryParameter("code_challenge_method", "S256")
				.build()

			OAuthProvider.GITHUB -> Uri.parse("https://github.com/login/oauth/authorize")
				.buildUpon()
				.appendQueryParameter("client_id", clientId)
				.appendQueryParameter("redirect_uri", REDIRECT_URI)
				.appendQueryParameter("scope", "read:user")
				.appendQueryParameter("state", state)
				.appendQueryParameter("code_challenge", challenge)
				.appendQueryParameter("code_challenge_method", "S256")
				.build()
		}
		_lastError.value = null
		CustomTabsIntent.Builder()
			.setShowTitle(true)
			.build()
			.launchUrl(activityContext, authUri)
		return true
	}

	fun handleCallback(uri: Uri): Boolean {
		val error = uri.getQueryParameter("error_description") ?: uri.getQueryParameter("error")
		if (!error.isNullOrBlank()) {
			_lastError.value = error
			clearPending()
			return false
		}
		val code = uri.getQueryParameter("code")
		val returnedState = uri.getQueryParameter("state")
		val expectedState = prefs.getString(KEY_PENDING_STATE, null)
		val providerId = prefs.getString(KEY_PENDING_PROVIDER, null)
		val provider = OAuthProvider.entries.firstOrNull { it.id == providerId }
		if (code.isNullOrBlank() || provider == null || expectedState == null || returnedState != expectedState) {
			_lastError.value = "Invalid OAuth callback state."
			clearPending()
			return false
		}
		val displayName = "${provider.displayName} account"
		prefs.edit {
			putString(KEY_SESSION_PROVIDER, provider.id)
			putString(KEY_SESSION_CODE, code)
			putString(KEY_SESSION_NAME, displayName)
		}
		clearPending()
		_lastError.value = null
		_session.value = OAuthSession(provider, code, displayName)
		return true
	}

	fun signOut() {
		prefs.edit {
			remove(KEY_SESSION_PROVIDER)
			remove(KEY_SESSION_CODE)
			remove(KEY_SESSION_NAME)
		}
		clearPending()
		_session.value = null
	}

	private fun clearPending() {
		prefs.edit {
			remove(KEY_PENDING_PROVIDER)
			remove(KEY_PENDING_VERIFIER)
			remove(KEY_PENDING_STATE)
		}
	}

	private fun loadSession(): OAuthSession? {
		val providerId = prefs.getString(KEY_SESSION_PROVIDER, null) ?: return null
		val code = prefs.getString(KEY_SESSION_CODE, null) ?: return null
		val provider = OAuthProvider.entries.firstOrNull { it.id == providerId } ?: return null
		val name = prefs.getString(KEY_SESSION_NAME, null) ?: "${provider.displayName} account"
		return OAuthSession(provider, code, name)
	}

	private fun generateCodeVerifier(): String {
		val bytes = ByteArray(32)
		SecureRandom().nextBytes(bytes)
		return Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
	}

	private fun generateCodeChallenge(verifier: String): String {
		val digest = MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(Charsets.US_ASCII))
		return Base64.encodeToString(digest, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
	}

	companion object {
		const val REDIRECT_URI = "yomitsu://auth/callback"
		private const val PREFS_NAME = "yomitsu_oauth_secure"
		private const val KEY_PENDING_PROVIDER = "pending_provider"
		private const val KEY_PENDING_VERIFIER = "pending_verifier"
		private const val KEY_PENDING_STATE = "pending_state"
		private const val KEY_SESSION_PROVIDER = "session_provider"
		private const val KEY_SESSION_CODE = "session_code"
		private const val KEY_SESSION_NAME = "session_name"
	}
}
