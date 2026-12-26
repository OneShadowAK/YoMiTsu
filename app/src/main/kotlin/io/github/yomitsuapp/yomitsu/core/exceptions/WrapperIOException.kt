package io.github.yomitsuapp.yomitsu.core.exceptions

import okio.IOException

class WrapperIOException(override val cause: Exception) : IOException(cause)
