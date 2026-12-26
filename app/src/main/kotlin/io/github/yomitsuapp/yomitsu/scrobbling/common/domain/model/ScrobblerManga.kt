package io.github.yomitsuapp.yomitsu.scrobbling.common.domain.model

import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel

data class ScrobblerManga(
	val id: Long,
	val name: String,
	val altName: String?,
	val cover: String?,
	val url: String,
	val isBestMatch: Boolean,
	val extraTitles: List<String> = emptyList(),
	val isNovel: Boolean = false,
	val popularity: Int = 0,
	val externalIds: Map<ScrobblerService, Long> = emptyMap(),
) : ListModel {

	override fun areItemsTheSame(other: ListModel): Boolean {
		return other is ScrobblerManga && other.id == id
	}

	override fun toString(): String {
		return "ScrobblerManga #$id \"$name\" $url"
	}
}
