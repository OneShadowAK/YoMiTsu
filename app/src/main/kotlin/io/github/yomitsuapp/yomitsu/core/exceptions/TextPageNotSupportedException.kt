package io.github.yomitsuapp.yomitsu.core.exceptions

import java.io.IOException

/** A text chapter (a book) was handed to the image reader, which cannot show it. */
class TextPageNotSupportedException(message: String? = null) : IOException(message)
