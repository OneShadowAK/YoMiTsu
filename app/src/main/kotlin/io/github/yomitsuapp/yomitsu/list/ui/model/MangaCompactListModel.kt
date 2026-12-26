package io.github.yomitsuapp.yomitsu.list.ui.model

import io.github.yomitsuapp.yomitsu.core.ui.model.MangaOverride
import io.github.yomitsuapp.parsers.model.Manga

data class MangaCompactListModel(
	override val manga: Manga,
	override val override: MangaOverride?,
	val subtitle: String,
	override val counter: Int,
) : MangaListModel()
