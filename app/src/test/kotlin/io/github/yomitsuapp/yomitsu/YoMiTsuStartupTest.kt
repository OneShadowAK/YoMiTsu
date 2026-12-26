package io.github.yomitsuapp.yomitsu

import android.app.Application
import android.content.ComponentName
import android.content.pm.PackageManager
import io.github.yomitsuapp.parsers.model.MediaDomain
import io.github.yomitsuapp.yomitsu.core.model.displayLabel
import io.github.yomitsuapp.yomitsu.core.prefs.MediaPanelStore
import io.github.yomitsuapp.yomitsu.main.ui.MainActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.ConscryptMode

/**
 * Gate 1/2 startup verification using Robolectric:
 * verifies manifest components, authorities, package identity, and 5-panel store initialize cleanly
 * without stale `org.koitharu.kotatsu` class or provider references.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
@ConscryptMode(ConscryptMode.Mode.OFF)
class YoMiTsuStartupTest {

	@Test
	fun `application instantiates and manifest components resolve under yomitsuapp package`() {
		val app = RuntimeEnvironment.getApplication()
		assertNotNull(app)
		assertTrue(app.packageName.startsWith("io.github.yomitsuapp.yomitsu"))

		val pm = app.packageManager
		val pkgInfo = pm.getPackageInfo(
			app.packageName,
			PackageManager.GET_ACTIVITIES or PackageManager.GET_PROVIDERS or PackageManager.GET_SERVICES,
		)

		val mainComponent = ComponentName(app.packageName, MainActivity::class.java.name)
		val activityInfo = pm.getActivityInfo(mainComponent, 0)
		assertNotNull(activityInfo)

		pkgInfo.activities.orEmpty().forEach { info ->
			assertFalse("Stale kotatsu activity: ${info.name}", info.name.startsWith("org.koitharu.kotatsu"))
		}
		pkgInfo.services.orEmpty().forEach { info ->
			assertFalse("Stale kotatsu service: ${info.name}", info.name.startsWith("org.koitharu.kotatsu"))
		}
		pkgInfo.providers.orEmpty().forEach { info ->
			assertFalse("Stale kotatsu provider: ${info.name}", info.name.startsWith("org.koitharu.kotatsu"))
			assertFalse("Stale kotatsu authority: ${info.authority}", info.authority.orEmpty().contains("org.koitharu.kotatsu"))
		}
	}

	@Test
	fun `five panel store persists across all MediaDomain values`() {
		val app = RuntimeEnvironment.getApplication()
		val store = MediaPanelStore(app)
		assertEquals(5, MediaDomain.entries.size)
		for (domain in MediaDomain.entries) {
			store.select(domain)
			assertEquals(domain, store.activeDomain.value)
			assertTrue(domain.displayLabel().isNotBlank())
		}
	}
}
