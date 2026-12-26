package io.github.yomitsuapp.yomitsu.details.domain

import io.github.yomitsuapp.yomitsu.core.util.LocaleStringComparator
import io.github.yomitsuapp.yomitsu.details.ui.model.MangaBranch

class BranchComparator : Comparator<MangaBranch> {

	private val delegate = LocaleStringComparator()

	override fun compare(o1: MangaBranch, o2: MangaBranch): Int = delegate.compare(o1.name, o2.name)
}
