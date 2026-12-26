package io.github.yomitsuapp.yomitsu.reader.ui

import io.github.yomitsuapp.yomitsu.bookmarks.domain.Bookmark
import io.github.yomitsuapp.parsers.model.MangaChapter
import io.github.yomitsuapp.yomitsu.reader.ui.pager.ReaderPage

interface ReaderNavigationCallback {

	fun onPageSelected(page: ReaderPage): Boolean

	fun onChapterSelected(chapter: MangaChapter): Boolean

	fun onBookmarkSelected(bookmark: Bookmark): Boolean = onPageSelected(
		ReaderPage(bookmark.toMangaPage(), bookmark.page, bookmark.chapterId),
	)
}
