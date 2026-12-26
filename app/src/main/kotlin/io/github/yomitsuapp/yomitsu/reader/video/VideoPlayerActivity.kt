package io.github.yomitsuapp.yomitsu.reader.video

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import android.widget.PopupMenu
import androidx.annotation.OptIn
import androidx.core.content.IntentCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import androidx.core.view.updatePadding
import androidx.lifecycle.lifecycleScope
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import androidx.media3.ui.TrackSelectionDialogBuilder
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.parsers.model.MangaChapter
import io.github.yomitsuapp.parsers.model.MangaPage
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.nav.MangaIntent
import io.github.yomitsuapp.yomitsu.core.nav.ReaderIntent
import io.github.yomitsuapp.yomitsu.reader.ui.ReaderState
import io.github.yomitsuapp.yomitsu.core.parser.MangaDataRepository
import io.github.yomitsuapp.yomitsu.core.parser.MangaRepository
import io.github.yomitsuapp.yomitsu.core.ui.BaseFullscreenActivity
import io.github.yomitsuapp.yomitsu.databinding.ActivityVideoPlayerBinding
import io.github.yomitsuapp.yomitsu.history.data.HistoryRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

/**
 * Native Media3 (ExoPlayer) video player for `ANIME`, `DONGHUA`, and `DRAMA` episodes.
 * Supports multi-server dropdown switching, soft-subtitle track selection, immersive auto-hide controls,
 * and automatic Room watch-progress synchronization.
 */
@AndroidEntryPoint
@OptIn(UnstableApi::class)
class VideoPlayerActivity : BaseFullscreenActivity<ActivityVideoPlayerBinding>() {

	@Inject
	lateinit var mangaRepositoryFactory: MangaRepository.Factory

	@Inject
	lateinit var mangaDataRepository: MangaDataRepository

	@Inject
	lateinit var historyRepository: HistoryRepository

	private var player: ExoPlayer? = null
	private var progressJob: Job? = null
	private var manga: Manga? = null
	private var currentChapter: MangaChapter? = null
	private var servers: List<MangaPage> = emptyList()
	private var selectedServerIndex: Int = 0

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
		setContentView(ActivityVideoPlayerBinding.inflate(layoutInflater))

		viewBinding.buttonBack.setOnClickListener { finish() }
		viewBinding.buttonServer.setOnClickListener(::showServerMenu)
		viewBinding.buttonSubtitles.setOnClickListener { showSubtitlePicker() }
		viewBinding.buttonOpenBrowser.setOnClickListener { openCurrentServerExternally() }

		viewBinding.playerView.setControllerVisibilityListener(
			PlayerView.ControllerVisibilityListener { visibility ->
				val visible = visibility == View.VISIBLE
				viewBinding.topBar.isVisible = visible
				systemUiController.setSystemUiVisible(visible)
			},
		)

		systemUiController.setSystemUiVisible(false)
		initPlayer()
		loadEpisode()
	}

	override fun onApplyWindowInsets(v: View, insets: WindowInsetsCompat): WindowInsetsCompat {
		val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
		viewBinding.topBar.updatePadding(top = bars.top + dp(8), left = bars.left + dp(8), right = bars.right + dp(12))
		return insets
	}

	private fun initPlayer() {
		val dataSourceFactory = DefaultHttpDataSource.Factory()
			.setUserAgent("YoMiTsu/4.0 (Android; Media3)")
			.setAllowCrossProtocolRedirects(true)
		val exo = ExoPlayer.Builder(this)
			.setMediaSourceFactory(DefaultMediaSourceFactory(dataSourceFactory))
			.build()
		exo.addListener(
			object : Player.Listener {
				override fun onPlaybackStateChanged(playbackState: Int) {
					viewBinding.progressLoading.isVisible = playbackState == Player.STATE_BUFFERING
					if (playbackState == Player.STATE_ENDED) {
						saveWatchProgress(force = true)
					}
				}

				override fun onPlayerError(error: PlaybackException) {
					viewBinding.progressLoading.isVisible = false
					showFallback(error.localizedMessage)
				}
			},
		)
		player = exo
		viewBinding.playerView.player = exo
	}

	private fun loadEpisode() {
		val mangaIntent = MangaIntent(intent)
		val requestedChapterId = IntentCompat.getParcelableExtra(intent, ReaderIntent.EXTRA_STATE, ReaderState::class.java)
			?.chapterId?.takeIf { it != 0L }
		lifecycleScope.launch {
			viewBinding.progressLoading.isVisible = true
			viewBinding.fallbackPanel.isVisible = false
			val resolvedManga = withContext(Dispatchers.IO) {
				mangaIntent.manga ?: mangaDataRepository.findMangaById(mangaIntent.mangaId, withChapters = true)
			}
			if (resolvedManga == null) {
				showFallback(getString(R.string.video_playback_error))
				return@launch
			}
			val repo = mangaRepositoryFactory.create(resolvedManga.source)
			val detailed = withContext(Dispatchers.IO) {
				if (resolvedManga.chapters.isNullOrEmpty()) {
					runCatching { repo.getDetails(resolvedManga) }.getOrDefault(resolvedManga)
				} else {
					resolvedManga
				}
			}
			manga = detailed
			val chapters = detailed.chapters.orEmpty()
			val chapter = chapters.firstOrNull { it.id == requestedChapterId } ?: chapters.firstOrNull()
			if (chapter == null) {
				showFallback(getString(R.string.no_episodes))
				return@launch
			}
			currentChapter = chapter
			viewBinding.textViewSeriesTitle.text = detailed.title
			viewBinding.textViewEpisodeTitle.text = chapter.title ?: getString(R.string.episode_d_of_d, 1, chapters.size)

			val pages = withContext(Dispatchers.IO) {
				runCatching { repo.getPages(chapter) }.getOrDefault(emptyList())
			}
			if (pages.isEmpty()) {
				showFallback(getString(R.string.video_playback_error))
				return@launch
			}
			servers = pages
			viewBinding.buttonServer.isVisible = pages.size > 1
			playServer(0)
			startProgressLoop()
		}
	}

	private fun playServer(index: Int) {
		val page = servers.getOrNull(index) ?: return
		selectedServerIndex = index
		viewBinding.buttonServer.text = "Server ${index + 1}"
		viewBinding.fallbackPanel.isVisible = false
		viewBinding.progressLoading.isVisible = true

		val lower = page.url.lowercase()
		val looksDirect = lower.contains(".m3u8") || lower.contains(".mp4") || lower.contains(".mkv") || lower.contains(".webm")
		if (!looksDirect) {
			viewBinding.progressLoading.isVisible = false
			showFallback("Embed stream detected. Open in external player/browser.")
			return
		}
		player?.apply {
			setMediaItem(MediaItem.fromUri(page.url))
			prepare()
			playWhenReady = true
		}
	}

	private fun showServerMenu(anchor: View) {
		val popup = PopupMenu(this, anchor)
		servers.forEachIndexed { idx, page ->
			val label = if (page.url.contains(".m3u8", ignoreCase = true)) {
				"Server ${idx + 1} (HLS)"
			} else {
				"Server ${idx + 1}"
			}
			popup.menu.add(0, idx, idx, label)
		}
		popup.setOnMenuItemClickListener { item ->
			playServer(item.itemId)
			true
		}
		popup.show()
	}

	private fun showSubtitlePicker() {
		val exo = player ?: return
		TrackSelectionDialogBuilder(this, getString(R.string.subtitles), exo, C.TRACK_TYPE_TEXT)
			.setAllowAdaptiveSelections(false)
			.setShowDisableOption(true)
			.build()
			.show()
	}

	private fun showFallback(message: String?) {
		viewBinding.textViewFallback.text = message ?: getString(R.string.video_playback_error)
		viewBinding.fallbackPanel.isVisible = true
	}

	private fun openCurrentServerExternally() {
		val target = servers.getOrNull(selectedServerIndex)?.url ?: currentChapter?.url ?: return
		runCatching {
			startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(target)))
		}
	}

	private fun startProgressLoop() {
		progressJob?.cancel()
		progressJob = lifecycleScope.launch {
			while (isActive) {
				delay(15_000L)
				if (player?.isPlaying == true) {
					saveWatchProgress(force = false)
				}
			}
		}
	}

	private fun saveWatchProgress(force: Boolean) {
		val m = manga ?: return
		val ch = currentChapter ?: return
		val chapters = m.chapters ?: return
		val idx = chapters.indexOfFirst { it.id == ch.id }.takeIf { it >= 0 } ?: 0
		val duration = player?.duration?.takeIf { it > 0L } ?: 1L
		val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
		val epFraction = (pos.toFloat() / duration.toFloat()).coerceIn(0f, 1f)
		val overallPercent = ((idx + epFraction) / chapters.size.coerceAtLeast(1)).coerceIn(0f, 1f)
		lifecycleScope.launch(Dispatchers.IO) {
			runCatching {
				historyRepository.addOrUpdate(
					manga = m,
					chapterId = ch.id,
					page = (pos / 1000L).toInt(),
					scroll = 0,
					percent = overallPercent,
					force = force,
				)
			}
		}
	}

	override fun onPause() {
		saveWatchProgress(force = false)
		player?.pause()
		super.onPause()
	}

	override fun onDestroy() {
		progressJob?.cancel()
		player?.release()
		player = null
		super.onDestroy()
	}

	private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
}
