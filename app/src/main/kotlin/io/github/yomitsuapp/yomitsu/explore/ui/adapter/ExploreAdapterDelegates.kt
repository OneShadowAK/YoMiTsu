package io.github.yomitsuapp.yomitsu.explore.ui.adapter

import android.view.View
import androidx.core.content.ContextCompat
import androidx.core.text.bold
import androidx.core.text.buildSpannedString
import com.hannesdorfmann.adapterdelegates4.dsl.adapterDelegateViewBinding
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.model.getSummary
import io.github.yomitsuapp.yomitsu.core.model.getTitle
import io.github.yomitsuapp.yomitsu.core.ui.BaseListAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.AdapterDelegateClickListenerAdapter
import io.github.yomitsuapp.yomitsu.core.ui.list.OnListItemClickListener
import io.github.yomitsuapp.yomitsu.core.util.ext.drawableStart
import io.github.yomitsuapp.yomitsu.core.util.ext.recyclerView
import io.github.yomitsuapp.yomitsu.core.util.ext.setProgressIcon
import io.github.yomitsuapp.yomitsu.core.util.ext.setTooltipCompat
import io.github.yomitsuapp.yomitsu.core.util.ext.textAndVisible
import io.github.yomitsuapp.yomitsu.databinding.ItemExploreButtonsBinding
import io.github.yomitsuapp.yomitsu.databinding.ItemExploreSourceGridBinding
import io.github.yomitsuapp.yomitsu.databinding.ItemExploreSourceListBinding
import io.github.yomitsuapp.yomitsu.databinding.ItemRecommendationBinding
import io.github.yomitsuapp.yomitsu.databinding.ItemRecommendationMangaBinding
import io.github.yomitsuapp.yomitsu.explore.ui.model.ExploreButtons
import io.github.yomitsuapp.yomitsu.explore.ui.model.MangaSourceItem
import io.github.yomitsuapp.yomitsu.explore.ui.model.RecommendationsItem
import io.github.yomitsuapp.yomitsu.list.ui.adapter.ListItemType
import io.github.yomitsuapp.yomitsu.list.ui.model.ListModel
import io.github.yomitsuapp.yomitsu.list.ui.model.MangaCompactListModel
import io.github.yomitsuapp.parsers.model.Manga
import io.github.yomitsuapp.yomitsu.sourcescore.ui.HotSourceMarker

fun exploreButtonsAD(
	clickListener: View.OnClickListener,
) = adapterDelegateViewBinding<ExploreButtons, ListModel, ItemExploreButtonsBinding>(
	{ layoutInflater, parent -> ItemExploreButtonsBinding.inflate(layoutInflater, parent, false) },
) {

	binding.buttonBookmarks.setOnClickListener(clickListener)
	binding.buttonDownloads.setOnClickListener(clickListener)
	binding.buttonLocal.setOnClickListener(clickListener)
	binding.buttonBooksNovels.setOnClickListener(clickListener)
	binding.buttonCatalogues.setOnClickListener(clickListener)
	binding.buttonRandom.setOnClickListener(clickListener)
	binding.buttonPresets.setOnClickListener(clickListener)
	binding.buttonPresetsDropdown.setOnClickListener(clickListener)

	bind {
		if (item.isRandomLoading) {
			binding.buttonRandom.setProgressIcon()
		} else {
			binding.buttonRandom.setIconResource(R.drawable.ic_dice)
		}
		binding.buttonRandom.isClickable = !item.isRandomLoading
		val presetName = item.activePresetName
		if (presetName != null) {
			binding.buttonPresets.text = presetName
		} else {
			binding.buttonPresets.setText(R.string.source_presets)
		}
	}
}

fun exploreRecommendationItemAD(
	itemClickListener: OnListItemClickListener<Manga>,
) = adapterDelegateViewBinding<RecommendationsItem, ListModel, ItemRecommendationBinding>(
	{ layoutInflater, parent -> ItemRecommendationBinding.inflate(layoutInflater, parent, false) },
) {

	val adapter = BaseListAdapter<MangaCompactListModel>()
		.addDelegate(ListItemType.MANGA_LIST, recommendationMangaItemAD(itemClickListener))
	binding.pager.adapter = adapter
	binding.pager.recyclerView?.isNestedScrollingEnabled = false
	binding.dots.bindToViewPager(binding.pager)

	bind {
		adapter.items = item.manga
	}
}

fun recommendationMangaItemAD(
	itemClickListener: OnListItemClickListener<Manga>,
) = adapterDelegateViewBinding<MangaCompactListModel, MangaCompactListModel, ItemRecommendationMangaBinding>(
	{ layoutInflater, parent -> ItemRecommendationMangaBinding.inflate(layoutInflater, parent, false) },
) {

	binding.root.setOnClickListener { v ->
		itemClickListener.onItemClick(item.manga, v)
	}
	bind {
		binding.textViewTitle.text = item.manga.title
		binding.textViewSubtitle.textAndVisible = item.subtitle
		binding.imageViewCover.setImageAsync(item.manga.coverUrl, item.manga.source)
	}
}


fun exploreSourceListItemAD(
	listener: OnListItemClickListener<MangaSourceItem>,
) = adapterDelegateViewBinding<MangaSourceItem, ListModel, ItemExploreSourceListBinding>(
	{ layoutInflater, parent ->
		ItemExploreSourceListBinding.inflate(
			layoutInflater,
			parent,
			false,
		)
	},
	on = { item, _, _ -> item is MangaSourceItem && !item.isGrid },
) {

	AdapterDelegateClickListenerAdapter(this, listener).attach(itemView)
	val iconPinned = ContextCompat.getDrawable(context, R.drawable.ic_pin_small)
	val hotMarker = HotSourceMarker(context)

	bind {
		binding.textViewTitle.text = hotMarker.decorate(item.source.getTitle(context), item.isTrending, atStart = true)
		binding.textViewTitle.drawableStart = if (item.source.isPinned) iconPinned else null
		binding.textViewSubtitle.text = item.source.getSummary(context)
		binding.imageViewIcon.setImageAsync(item.source)
	}
}

fun exploreSourceGridItemAD(
	listener: OnListItemClickListener<MangaSourceItem>,
) = adapterDelegateViewBinding<MangaSourceItem, ListModel, ItemExploreSourceGridBinding>(
	{ layoutInflater, parent ->
		ItemExploreSourceGridBinding.inflate(
			layoutInflater,
			parent,
			false,
		)
	},
	on = { item, _, _ -> item is MangaSourceItem && item.isGrid },
) {

	AdapterDelegateClickListenerAdapter(this, listener).attach(itemView)
	val iconPinned = ContextCompat.getDrawable(context, R.drawable.ic_pin_small)
	val hotMarker = HotSourceMarker(context)

	bind {
		val title = item.source.getTitle(context)
		itemView.setTooltipCompat(
			buildSpannedString {
				bold {
					append(title)
				}
				appendLine()
				append(item.source.getSummary(context))
			},
		)
		binding.textViewTitle.text = hotMarker.decorate(title, item.isTrending, atStart = true)
		binding.textViewTitle.drawableStart = if (item.source.isPinned) iconPinned else null
		binding.imageViewIcon.setImageAsync(item.source)
	}
}
