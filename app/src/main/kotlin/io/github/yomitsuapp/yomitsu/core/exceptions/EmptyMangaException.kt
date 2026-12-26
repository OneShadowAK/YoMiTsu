package io.github.yomitsuapp.yomitsu.core.exceptions

import io.github.yomitsuapp.yomitsu.details.ui.pager.EmptyMangaReason
import io.github.yomitsuapp.parsers.model.Manga

class EmptyMangaException(
    val reason: EmptyMangaReason?,
    val manga: Manga,
    cause: Throwable?
) : IllegalStateException(cause)
