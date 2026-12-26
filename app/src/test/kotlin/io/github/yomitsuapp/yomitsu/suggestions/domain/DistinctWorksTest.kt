package io.github.yomitsuapp.yomitsu.suggestions.domain

import org.junit.Assert.assertEquals
import org.junit.Test
import io.github.yomitsuapp.yomitsu.discover.domain.DiscoverRanking
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.yomitsu.core.model.UnknownMangaSource

class DistinctWorksTest {

	private fun manga(id: Long, title: String, vararg alt: String) = Manga(
		id = id,
		title = title,
		altTitles = alt.toSet(),
		url = "/$id",
		publicUrl = "https://example.org/$id",
		rating = -1f,
		contentRating = null,
		coverUrl = null,
		tags = emptySet(),
		state = null,
		authors = emptySet(),
		source = UnknownMangaSource,
	)

	@Test
	fun `the same title on two sources keeps the first, best scored copy`() {
		val list = listOf(manga(1, "Solo Leveling"), manga(2, "Other"), manga(3, "solo-leveling!"))
		assertEquals(listOf(1L, 2L), DiscoverRanking.distinctWorks(list).map { it.id })
	}

	@Test
	fun `a title that is another's alternative title is the same work`() {
		val list = listOf(manga(1, "Ore dake Level Up na Ken", "Solo Leveling"), manga(2, "Solo Leveling"), manga(3, "Tower of God"))
		assertEquals(listOf(1L, 3L), DiscoverRanking.distinctWorks(list).map { it.id })
	}

	@Test
	fun `an alternative title shared by two entries merges them`() {
		val list = listOf(manga(1, "A", "Shared"), manga(2, "B", "shared"), manga(3, "C"))
		assertEquals(listOf(1L, 3L), DiscoverRanking.distinctWorks(list).map { it.id })
	}

	@Test
	fun `distinct works are all kept and nothing is merged through an empty name`() {
		val list = listOf(manga(1, "!!!"), manga(2, "???"), manga(3, "A"))
		assertEquals(listOf(1L, 2L, 3L), DiscoverRanking.distinctWorks(list).map { it.id })
	}
}
