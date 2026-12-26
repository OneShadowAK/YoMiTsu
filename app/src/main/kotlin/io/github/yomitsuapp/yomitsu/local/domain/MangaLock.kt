package io.github.yomitsuapp.yomitsu.local.domain

import io.github.yomitsuapp.yomitsu.core.util.MultiMutex
import io.github.yomitsuapp.parsers.model.Manga
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class MangaLock @Inject constructor() : MultiMutex<Manga>()
