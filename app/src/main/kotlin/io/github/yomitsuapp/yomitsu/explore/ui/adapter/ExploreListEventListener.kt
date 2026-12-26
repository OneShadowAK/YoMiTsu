package io.github.yomitsuapp.yomitsu.explore.ui.adapter

import android.view.View
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListHeaderClickListener
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListStateHolderListener

interface ExploreListEventListener : ListStateHolderListener, View.OnClickListener, ListHeaderClickListener
