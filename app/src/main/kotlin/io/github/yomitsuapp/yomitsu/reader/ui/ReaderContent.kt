package io.github.yomitsuapp.yomitsu.reader.ui

import io.github.yomitsuapp.yomitsu.reader.ui.pager.ReaderPage

data class ReaderContent(
	val pages: List<ReaderPage>,
	val state: ReaderState?
)