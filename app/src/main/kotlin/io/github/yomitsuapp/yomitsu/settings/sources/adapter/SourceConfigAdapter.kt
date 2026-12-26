package io.github.yomitsuapp.yomitsu.settings.sources.adapter

import io.github.yomitsuapp.yomitsu.core.ui.ReorderableListAdapter
import io.github.yomitsuapp.yomitsu.settings.sources.model.SourceConfigItem

class SourceConfigAdapter(
	listener: SourceConfigListener,
) : ReorderableListAdapter<SourceConfigItem>() {

	init {
		with(delegatesManager) {
			addDelegate(sourceConfigItemDelegate2(listener))
			addDelegate(sourceConfigEmptySearchDelegate())
			addDelegate(sourceConfigTipDelegate(listener))
		}
	}
}
