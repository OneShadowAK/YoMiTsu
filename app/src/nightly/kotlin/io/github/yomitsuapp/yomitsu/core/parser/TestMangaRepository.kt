package io.github.yomitsuapp.yomitsu.core.parser

import io.github.yomitsuapp.yomitsu.core.cache.MemoryContentCache
import io.github.yomitsuapp.yomitsu.core.model.TestMangaSource
import io.github.yomitsuapp.parsers.MangaLoaderContext

@Suppress("unused")
class TestMangaRepository(
	private val loaderContext: MangaLoaderContext,
	cache: MemoryContentCache
) : EmptyMangaRepository(TestMangaSource)
