package io.github.yomitsuapp.yomitsu.browser.cloudflare

import io.github.yomitsuapp.yomitsu.browser.BrowserCallback

interface CloudFlareCallback : BrowserCallback {

	override fun onTitleChanged(title: CharSequence, subtitle: CharSequence?) = Unit

	fun onPageLoaded()

	fun onCheckPassed()

	fun onLoopDetected()
}
