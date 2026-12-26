package io.github.yomitsuapp.yomitsu.list.ui.adapter

import io.github.yomitsuapp.yomitsu.list.domain.ListFilterOption

interface QuickFilterClickListener {

	fun onFilterOptionClick(option: ListFilterOption)
}
