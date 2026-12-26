package io.github.yomitsuapp.yomitsu.settings.appearance

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.Toast
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.Fragment
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.icons.AppIconCatalog
import io.github.yomitsuapp.yomitsu.core.icons.AppIconEntry
import io.github.yomitsuapp.yomitsu.core.icons.AppIconManager
import io.github.yomitsuapp.yomitsu.core.icons.IconCategory
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationCatalog
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationPrefs
import javax.inject.Inject

private val NekoBg = Color(0xFF0D0D12)
private val NekoCard = Color(0xFF161324)
private val NekoCardAlt = Color(0xFF1E1A30)
private val NekoPurple = Color(0xFF8B5CF6)
private val NekoLavender = Color(0xFFC4A7E7)
private val NekoSakura = Color(0xFFF472B6)
private val NekoTextMuted = Color(0xFFA59BBA)

@AndroidEntryPoint
class AppIconPickerFragment : Fragment() {

	@Inject
	lateinit var appIconManager: AppIconManager

	@Inject
	lateinit var startupAnimationPrefs: StartupAnimationPrefs

	override fun onCreateView(
		inflater: LayoutInflater,
		container: ViewGroup?,
		savedInstanceState: Bundle?,
	): View = ComposeView(requireContext()).apply {
		setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
		setContent {
			MaterialTheme {
				AppIconPickerScreen(
					appIconManager = appIconManager,
					startupAnimationPrefs = startupAnimationPrefs,
				)
			}
		}
	}

	override fun onResume() {
		super.onResume()
		activity?.title = "App Icon"
	}
}

private enum class PickerTab(val label: String) {
	ALL("All (37)"),
	FAVORITES("Favorites"),
	RECENT("Recent"),
	ORIGINAL(IconCategory.ORIGINAL.label),
	READER(IconCategory.READER.label),
	STREAMER(IconCategory.STREAMER.label),
	MOBILE(IconCategory.MOBILE.label),
	COZY(IconCategory.COZY.label),
	MINIMAL(IconCategory.MINIMAL.label),
}

@Composable
private fun AppIconPickerScreen(
	appIconManager: AppIconManager,
	startupAnimationPrefs: StartupAnimationPrefs,
) {
	val context = LocalContext.current
	val activeIcon by appIconManager.activeIcon.collectAsState()
	val favorites by appIconManager.favorites.collectAsState()
	val recents by appIconManager.recentIds.collectAsState()
	val animConfig by startupAnimationPrefs.config.collectAsState()
	var selectedTab by remember { mutableStateOf(PickerTab.ALL) }

	val filteredIcons = remember(selectedTab, favorites, recents) {
		when (selectedTab) {
			PickerTab.ALL -> AppIconCatalog.entries
			PickerTab.FAVORITES -> AppIconCatalog.entries.filter { it.id in favorites }
			PickerTab.RECENT -> recents.mapNotNull { id -> AppIconCatalog.entries.firstOrNull { it.id == id } }
			PickerTab.ORIGINAL -> AppIconCatalog.entries.filter { it.category == IconCategory.ORIGINAL }
			PickerTab.READER -> AppIconCatalog.entries.filter { it.category == IconCategory.READER }
			PickerTab.STREAMER -> AppIconCatalog.entries.filter { it.category == IconCategory.STREAMER }
			PickerTab.MOBILE -> AppIconCatalog.entries.filter { it.category == IconCategory.MOBILE }
			PickerTab.COZY -> AppIconCatalog.entries.filter { it.category == IconCategory.COZY }
			PickerTab.MINIMAL -> AppIconCatalog.entries.filter { it.category == IconCategory.MINIMAL }
		}
	}

	Surface(
		modifier = Modifier.fillMaxSize(),
		color = NekoBg,
	) {
		LazyVerticalGrid(
			columns = GridCells.Fixed(3),
			contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 32.dp),
			horizontalArrangement = Arrangement.spacedBy(10.dp),
			verticalArrangement = Arrangement.spacedBy(12.dp),
		) {
			item(span = { GridItemSpan(3) }) {
				ActiveIconPreviewCard(
					entry = activeIcon,
					pairWithAnimation = animConfig.pairWithIcon,
					onTogglePair = { startupAnimationPrefs.setPairWithIcon(it) },
				)
			}

			item(span = { GridItemSpan(3) }) {
				LazyRow(
					horizontalArrangement = Arrangement.spacedBy(8.dp),
					contentPadding = PaddingValues(vertical = 4.dp),
				) {
					items(PickerTab.entries) { tab ->
						val isSelected = selectedTab == tab
						FilterChip(
							selected = isSelected,
							onClick = { selectedTab = tab },
							label = {
								Text(
									text = tab.label,
									fontSize = 12.sp,
									fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
									maxLines = 1,
								)
							},
							colors = FilterChipDefaults.filterChipColors(
								containerColor = NekoCard,
								labelColor = NekoLavender,
								selectedContainerColor = NekoPurple.copy(alpha = 0.28f),
								selectedLabelColor = Color.White,
							),
							border = FilterChipDefaults.filterChipBorder(
								enabled = true,
								selected = isSelected,
								borderColor = NekoPurple.copy(alpha = 0.3f),
								selectedBorderColor = NekoPurple,
							),
						)
					}
				}
			}

			if (filteredIcons.isEmpty()) {
				item(span = { GridItemSpan(3) }) {
					Box(
						modifier = Modifier
							.fillMaxWidth()
							.padding(vertical = 48.dp),
						contentAlignment = Alignment.Center,
					) {
						Column(horizontalAlignment = Alignment.CenterHorizontally) {
							Image(
								painter = painterResource(R.drawable.neko_empty_state),
								contentDescription = null,
								modifier = Modifier
									.size(96.dp)
									.clip(RoundedCornerShape(24.dp)),
							)
							Spacer(Modifier.height(12.dp))
							Text(
								text = if (selectedTab == PickerTab.FAVORITES) {
									"Tap the heart on any Neko icon to pin favorites"
								} else {
									"No recently switched icons yet"
								},
								color = NekoTextMuted,
								fontSize = 13.sp,
								textAlign = TextAlign.Center,
							)
						}
					}
				}
			} else {
				items(filteredIcons, key = { it.id }) { entry ->
					IconTile(
						entry = entry,
						isActive = entry.id == activeIcon.id,
						isFavorite = entry.id in favorites,
						onClick = {
							val ok = appIconManager.selectIcon(entry)
							if (ok) {
								if (animConfig.pairWithIcon) {
									startupAnimationPrefs.setSelectedAnimation(entry.pairedAnimationId)
								}
								Toast.makeText(
									context,
									"Launcher icon set to ${entry.title}",
									Toast.LENGTH_SHORT,
								).show()
							} else {
								Toast.makeText(context, "Unable to switch launcher icon", Toast.LENGTH_SHORT).show()
							}
						},
						onToggleFavorite = { appIconManager.toggleFavorite(entry.id) },
					)
				}
			}
		}
	}
}

@Composable
private fun ActiveIconPreviewCard(
	entry: AppIconEntry,
	pairWithAnimation: Boolean,
	onTogglePair: (Boolean) -> Unit,
) {
	val pairedAnim = remember(entry.pairedAnimationId) {
		StartupAnimationCatalog.findById(entry.pairedAnimationId)
	}
	Column(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(24.dp))
			.background(
				Brush.linearGradient(
					listOf(NekoCardAlt, NekoCard, Color(0xFF21163A)),
				),
			)
			.border(1.dp, NekoPurple.copy(alpha = 0.5f), RoundedCornerShape(24.dp))
			.padding(16.dp),
		verticalArrangement = Arrangement.spacedBy(12.dp),
	) {
		Row(verticalAlignment = Alignment.CenterVertically) {
			Box(
				modifier = Modifier
					.size(72.dp)
					.clip(RoundedCornerShape(18.dp))
					.background(NekoBg)
					.border(1.5.dp, NekoPurple, RoundedCornerShape(18.dp)),
				contentAlignment = Alignment.Center,
			) {
				Image(
					painter = painterResource(entry.previewRes),
					contentDescription = entry.title,
					contentScale = ContentScale.Crop,
					modifier = Modifier.fillMaxSize(),
				)
			}
			Spacer(Modifier.width(14.dp))
			Column(modifier = Modifier.weight(1f)) {
				Text(
					text = "ACTIVE ICON • LOCKED",
					color = NekoSakura,
					fontSize = 10.sp,
					fontWeight = FontWeight.Bold,
					letterSpacing = 1.sp,
				)
				Text(
					text = entry.title,
					color = Color.White,
					fontSize = 18.sp,
					fontWeight = FontWeight.Bold,
					maxLines = 1,
					overflow = TextOverflow.Ellipsis,
				)
				Text(
					text = entry.subtitle,
					color = NekoLavender,
					fontSize = 12.sp,
					maxLines = 2,
					overflow = TextOverflow.Ellipsis,
				)
			}
		}
		Row(
			modifier = Modifier
				.fillMaxWidth()
				.clip(RoundedCornerShape(14.dp))
				.background(NekoBg.copy(alpha = 0.55f))
				.padding(horizontal = 12.dp, vertical = 8.dp),
			verticalAlignment = Alignment.CenterVertically,
		) {
			Column(modifier = Modifier.weight(1f)) {
				Text(
					text = "Pair with Startup Animation",
					color = Color.White,
					fontSize = 13.sp,
					fontWeight = FontWeight.Medium,
				)
				Text(
					text = "Auto-selects \"${pairedAnim.title}\" when switching icon",
					color = NekoTextMuted,
					fontSize = 11.sp,
					maxLines = 1,
					overflow = TextOverflow.Ellipsis,
				)
			}
			Switch(
				checked = pairWithAnimation,
				onCheckedChange = onTogglePair,
				colors = SwitchDefaults.colors(
					checkedThumbColor = Color.White,
					checkedTrackColor = NekoPurple,
					uncheckedTrackColor = NekoCardAlt,
				),
			)
		}
	}
}

@Composable
private fun IconTile(
	entry: AppIconEntry,
	isActive: Boolean,
	isFavorite: Boolean,
	onClick: () -> Unit,
	onToggleFavorite: () -> Unit,
) {
	val borderColor by animateColorAsState(
		targetValue = if (isActive) NekoPurple else NekoPurple.copy(alpha = 0.16f),
		label = "iconBorder",
	)
	val bgColor by animateColorAsState(
		targetValue = if (isActive) NekoCardAlt else NekoCard,
		label = "iconBg",
	)
	Column(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(18.dp))
			.background(bgColor)
			.border(if (isActive) 2.dp else 1.dp, borderColor, RoundedCornerShape(18.dp))
			.clickable(onClick = onClick)
			.padding(8.dp),
		horizontalAlignment = Alignment.CenterHorizontally,
	) {
		Box(
			modifier = Modifier
				.fillMaxWidth()
				.aspectRatio(1f)
				.clip(RoundedCornerShape(14.dp))
				.background(NekoBg),
		) {
			Image(
				painter = painterResource(entry.previewRes),
				contentDescription = entry.title,
				contentScale = ContentScale.Crop,
				modifier = Modifier.fillMaxSize(),
			)
			IconButton(
				onClick = onToggleFavorite,
				modifier = Modifier
					.align(Alignment.TopEnd)
					.padding(3.dp)
					.size(26.dp)
					.background(NekoBg.copy(alpha = 0.72f), CircleShape),
			) {
				Icon(
					painter = painterResource(if (isFavorite) R.drawable.ic_heart else R.drawable.ic_heart_outline),
					contentDescription = "Favorite",
					tint = if (isFavorite) NekoSakura else NekoLavender.copy(alpha = 0.8f),
					modifier = Modifier.size(14.dp),
				)
			}
			if (isActive) {
				Box(
					modifier = Modifier
						.align(Alignment.BottomStart)
						.padding(4.dp)
						.clip(RoundedCornerShape(8.dp))
						.background(NekoPurple)
						.padding(horizontal = 6.dp, vertical = 2.dp),
				) {
					Text("ACTIVE", color = Color.White, fontSize = 8.sp, fontWeight = FontWeight.Bold)
				}
			}
		}
		Spacer(Modifier.height(6.dp))
		Text(
			text = entry.title,
			color = if (isActive) Color.White else NekoLavender,
			fontSize = 11.sp,
			fontWeight = if (isActive) FontWeight.Bold else FontWeight.Medium,
			maxLines = 1,
			overflow = TextOverflow.Ellipsis,
			textAlign = TextAlign.Center,
		)
	}
}
