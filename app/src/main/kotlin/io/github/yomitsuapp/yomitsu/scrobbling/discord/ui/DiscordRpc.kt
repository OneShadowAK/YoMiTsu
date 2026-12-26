package io.github.yomitsuapp.yomitsu.scrobbling.discord.ui

import android.content.Context
import androidx.annotation.AnyThread
import dagger.hilt.android.ViewModelLifecycle
import dagger.hilt.android.lifecycle.RetainedLifecycle
import dagger.hilt.android.scopes.ViewModelScoped
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.LocalizedAppContext
import io.github.yomitsuapp.yomitsu.core.model.appUrl
import io.github.yomitsuapp.yomitsu.core.model.isLocal
import io.github.yomitsuapp.yomitsu.core.model.isNsfw
import io.github.yomitsuapp.yomitsu.core.prefs.AppSettings
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.yomitsu.reader.ui.pager.ReaderUiState
import io.github.yomitsuapp.yomitsu.scrobbling.discord.data.DiscordPresence
import io.github.yomitsuapp.yomitsu.scrobbling.discord.domain.DiscordCards
import javax.inject.Inject

@ViewModelScoped
class DiscordRpc @Inject constructor(
	@LocalizedAppContext private val context: Context,
	private val settings: AppSettings,
	private val presence: DiscordPresence,
	lifecycle: ViewModelLifecycle,
) : RetainedLifecycle.OnClearedListener {

	// Taken once so that the elapsed time on the profile does not restart at every page
	private var startedAt = 0L

	init {
		lifecycle.addOnClearedListener(this)
	}

	override fun onCleared() {
		clearRpc()
	}

	fun clearRpc() {
		presence.clear()
	}

	@AnyThread
	fun updateRpc(manga: Manga, state: ReaderUiState) {
		if (!settings.isDiscordRpcEnabled) {
			return
		}
		if (settings.isDiscordRpcSkipNsfw && manga.isNsfw()) {
			// With the app open this shows the browsing card in place of this manga
			presence.clear()
			return
		}
		val started = synchronized(this) {
			if (startedAt == 0L) {
				startedAt = System.currentTimeMillis()
			}
			startedAt
		}
		val appName = context.getString(R.string.app_name)
		val chapterLine = if (state.chaptersTotal > 0) {
			context.getString(R.string.chapter_d_of_d, state.chapterNumber, state.chaptersTotal)
		} else {
			null
		}
		val card = DiscordCards.build(
			title = manga.title,
			coverUrl = manga.coverUrl,
			chapterLine = chapterLine,
			// The link to a manga kept on the phone holds where its file is, which is nobody else's to read and
			// opens nothing for them
			mangaLink = if (manga.isLocal) null else manga.appUrl.toString(),
			appName = appName,
			appIconUrl = context.getString(R.string.app_icon_url),
			downloadUrl = context.getString(R.string.url_download),
			readLabel = context.getString(R.string.read_on_s, appName),
			downloadLabel = context.getString(R.string.discord_download_s, appName),
			readingText = context.getString(R.string.reading_s, manga.title),
			startedAt = started,
		)
		presence.show(card)
	}
}
