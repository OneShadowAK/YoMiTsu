package io.github.yomitsuapp.yomitsu.details.ui

import android.net.Uri
import android.os.Build
import androidx.core.net.toFile
import androidx.core.net.toUri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import io.github.yomitsuapp.yomitsu.core.model.isLocal
import io.github.yomitsuapp.yomitsu.core.model.isTextContent
import io.github.yomitsuapp.yomitsu.core.model.isTextPage
import io.github.yomitsuapp.yomitsu.core.util.ext.EventFlow
import io.github.yomitsuapp.yomitsu.core.util.ext.MutableEventFlow
import io.github.yomitsuapp.yomitsu.core.util.ext.call
import io.github.yomitsuapp.yomitsu.core.util.ext.printStackTraceDebug
import io.github.yomitsuapp.yomitsu.core.util.ext.processLifecycleScope
import io.github.yomitsuapp.yomitsu.local.data.LocalMangaRepository
import io.github.yomitsuapp.yomitsu.local.data.importer.txt.NoTextLayerException
import io.github.yomitsuapp.yomitsu.local.data.input.LocalMangaParser
import io.github.yomitsuapp.yomitsu.local.data.isEpubBook
import io.github.yomitsuapp.yomitsu.local.data.isPdfDocument
import io.github.yomitsuapp.yomitsu.local.domain.ExportEpubUseCase
import io.github.yomitsuapp.yomitsu.local.domain.MakeTextCopyUseCase
import io.github.yomitsuapp.yomitsu.local.domain.NothingToExportException
import io.github.yomitsuapp.parsers.model.Manga
import javax.inject.Inject

/**
 * The two long jobs of the details screen's menu that make a book: exporting a downloaded novel as an EPUB, and making
 * a text copy of a PDF. They live here and not in the screen, so that they go on when it is turned around.
 */
@HiltViewModel
class BookToolsViewModel @Inject constructor(
	private val exportUseCase: ExportEpubUseCase,
	private val textCopyUseCase: MakeTextCopyUseCase,
	private val localMangaRepository: LocalMangaRepository,
) : ViewModel() {

	class Progress(val isExport: Boolean, val done: Int, val total: Int)

	sealed interface Result {
		data object ExportDone : Result
		data object NothingToExport : Result
		class TextCopyDone(val fileName: String) : Result
		data object NoText : Result
		class Failed(val isExport: Boolean, val error: Throwable) : Result
	}

	private val exportableId = MutableStateFlow<Long?>(null)
	private val progressState = MutableStateFlow<Progress?>(null)
	private val resultEvent = MutableEventFlow<Result>()
	private var checkedId: Long? = null
	private var job: Job? = null

	/** The id of the title shown, once it is known to be a downloaded novel or book that can be exported. */
	val exportable: StateFlow<Long?> get() = exportableId

	/** Null when nothing is running. */
	val progress: StateFlow<Progress?> get() = progressState

	val results: EventFlow<Result> get() = resultEvent

	/** Looks once per title: it reads from the disk, which the menu must not wait for. */
	fun checkExportable(manga: Manga) {
		if (checkedId == manga.id) {
			return
		}
		checkedId = manga.id
		viewModelScope.launch {
			val ok = try {
				withContext(Dispatchers.IO) { isExportable(manga) }
			} catch (e: CancellationException) {
				throw e
			} catch (e: Exception) {
				e.printStackTraceDebug()
				false
			}
			exportableId.value = manga.id.takeIf { ok }
		}
	}

	private suspend fun isExportable(manga: Manga): Boolean {
		if (!manga.isLocal) {
			return false
		}
		val file = manga.url.toUri().toFile()
		// An EPUB already is what the export makes, and a PDF has no chapters of text
		if (file.isEpubBook || file.isPdfDocument) {
			return false
		}
		if (LocalMangaParser(manga.url.toUri()).getMangaInfo()?.isTextContent() == true) {
			return true
		}
		val chapter = (manga.chapters ?: localMangaRepository.getDetails(manga).chapters)?.firstOrNull() ?: return false
		return localMangaRepository.getPages(chapter).any { it.isTextPage() }
	}

	fun export(manga: Manga, destination: Uri) = start(isExport = true) {
		exportUseCase(manga, destination) { done, total -> progressState.value = Progress(true, done, total) }
		Result.ExportDone
	}

	fun makeTextCopy(manga: Manga) {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) {
			return
		}
		start(isExport = false) {
			val book = textCopyUseCase(manga.url.toUri().toFile()) { done, total ->
				progressState.value = Progress(false, done, total)
			}
			Result.TextCopyDone(book.name)
		}
	}

	private fun start(isExport: Boolean, block: suspend () -> Result) {
		if (job?.isActive == true) {
			return
		}
		progressState.value = Progress(isExport, 0, 0)
		// Not the screen's scope: leaving the screen would cancel a long export, and a book half made is a book lost
		job = processLifecycleScope.launch {
			val result = try {
				block()
			} catch (e: CancellationException) {
				throw e
			} catch (e: NothingToExportException) {
				Result.NothingToExport
			} catch (e: NoTextLayerException) {
				Result.NoText
			} catch (e: Exception) {
				e.printStackTraceDebug()
				Result.Failed(isExport, e)
			} finally {
				progressState.value = null
			}
			resultEvent.call(result)
		}
	}
}
