package io.github.yomitsuapp.yomitsu.settings.appearance

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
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
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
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
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.Fragment
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationCatalog
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationEntry
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationOverlay
import io.github.yomitsuapp.yomitsu.core.startup.StartupAnimationPrefs
import io.github.yomitsuapp.yomitsu.core.startup.StartupPersistenceMode
import javax.inject.Inject

private val StudioBg = Color(0xFF0D0D12)
private val StudioCard = Color(0xFF161324)
private val StudioCardAlt = Color(0xFF1E1A30)
private val StudioPurple = Color(0xFF8B5CF6)
private val StudioLavender = Color(0xFFC4A7E7)
private val StudioSakura = Color(0xFFF472B6)
private val StudioMuted = Color(0xFFA59BBA)

@AndroidEntryPoint
class StartupAnimationPickerFragment : Fragment() {

	@Inject
	lateinit var startupPrefs: StartupAnimationPrefs

	override fun onCreateView(
		inflater: LayoutInflater,
		container: ViewGroup?,
		savedInstanceState: Bundle?,
	): View = ComposeView(requireContext()).apply {
		setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
		setContent {
			MaterialTheme {
				StartupAnimationStudioScreen(startupPrefs)
			}
		}
	}

	override fun onResume() {
		super.onResume()
		activity?.title = "Startup Animation Studio"
	}
}

@Composable
private fun StartupAnimationStudioScreen(prefs: StartupAnimationPrefs) {
	val config by prefs.config.collectAsState()
	val activeEntry = remember(config.selectedAnimationId) {
		StartupAnimationCatalog.findById(config.selectedAnimationId)
	}
	var previewEntry by remember { mutableStateOf<StartupAnimationEntry?>(null) }

	Box(modifier = Modifier.fillMaxSize()) {
		Surface(modifier = Modifier.fillMaxSize(), color = StudioBg) {
			LazyVerticalGrid(
				columns = GridCells.Fixed(2),
				contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 36.dp),
				horizontalArrangement = Arrangement.spacedBy(10.dp),
				verticalArrangement = Arrangement.spacedBy(12.dp),
			) {
				// Active animation hero card + Preview button
				item(span = { GridItemSpan(2) }) {
					Column(
						modifier = Modifier
							.fillMaxWidth()
							.clip(RoundedCornerShape(24.dp))
							.background(Brush.linearGradient(listOf(StudioCardAlt, StudioCard, Color(0xFF21163A))))
							.border(1.dp, StudioPurple.copy(alpha = 0.5f), RoundedCornerShape(24.dp))
							.padding(16.dp),
						verticalArrangement = Arrangement.spacedBy(12.dp),
					) {
						Row(verticalAlignment = Alignment.CenterVertically) {
							Image(
								painter = painterResource(activeEntry.previewIconRes),
								contentDescription = activeEntry.title,
								contentScale = ContentScale.Crop,
								modifier = Modifier
									.size(64.dp)
									.clip(RoundedCornerShape(16.dp))
									.border(1.5.dp, StudioPurple, RoundedCornerShape(16.dp)),
							)
							Spacer(Modifier.width(12.dp))
							Column(modifier = Modifier.weight(1f)) {
								Text(
									text = "ACTIVE • ${config.persistenceMode.label.uppercase()}",
									color = StudioSakura,
									fontSize = 10.sp,
									fontWeight = FontWeight.Bold,
									letterSpacing = 1.sp,
								)
								Text(
									text = activeEntry.title,
									color = Color.White,
									fontSize = 18.sp,
									fontWeight = FontWeight.Bold,
								)
								Text(
									text = "${activeEntry.subtitle} • ${"%.1f".format(config.speedMultiplier)}x",
									color = StudioLavender,
									fontSize = 12.sp,
									maxLines = 2,
									overflow = TextOverflow.Ellipsis,
								)
							}
						}
						Button(
							onClick = { previewEntry = activeEntry },
							colors = ButtonDefaults.buttonColors(containerColor = StudioPurple, contentColor = Color.White),
							shape = RoundedCornerShape(14.dp),
							modifier = Modifier.fillMaxWidth(),
						) {
							Icon(
								painter = painterResource(R.drawable.ic_play),
								contentDescription = null,
								modifier = Modifier.size(18.dp),
							)
							Spacer(Modifier.width(8.dp))
							Text("Preview Animation", fontWeight = FontWeight.SemiBold)
						}
					}
				}

				// Persistence mode selector
				item(span = { GridItemSpan(2) }) {
					Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
						Text("Persistence Mode", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
						LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
							items(StartupPersistenceMode.entries) { mode ->
								val selected = config.persistenceMode == mode
								FilterChip(
									selected = selected,
									onClick = { prefs.setPersistenceMode(mode) },
									label = { Text(mode.label, fontSize = 12.sp) },
									colors = FilterChipDefaults.filterChipColors(
										containerColor = StudioCard,
										labelColor = StudioLavender,
										selectedContainerColor = StudioPurple.copy(alpha = 0.30f),
										selectedLabelColor = Color.White,
									),
									border = FilterChipDefaults.filterChipBorder(
										enabled = true,
										selected = selected,
										borderColor = StudioPurple.copy(alpha = 0.3f),
										selectedBorderColor = StudioPurple,
									),
								)
							}
						}
					}
				}

				// Speed selector
				item(span = { GridItemSpan(2) }) {
					Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
						Text("Playback Speed", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
						Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
							listOf(0.5f, 1.0f, 1.5f, 2.0f).forEach { speed ->
								val selected = kotlin.math.abs(config.speedMultiplier - speed) < 0.05f
								FilterChip(
									selected = selected,
									onClick = { prefs.setSpeed(speed) },
									label = { Text("${speed}x", fontSize = 12.sp, fontWeight = FontWeight.SemiBold) },
									colors = FilterChipDefaults.filterChipColors(
										containerColor = StudioCard,
										labelColor = StudioLavender,
										selectedContainerColor = StudioPurple.copy(alpha = 0.30f),
										selectedLabelColor = Color.White,
									),
									border = FilterChipDefaults.filterChipBorder(
										enabled = true,
										selected = selected,
										borderColor = StudioPurple.copy(alpha = 0.3f),
										selectedBorderColor = StudioPurple,
									),
								)
							}
						}
					}
				}

				// Grid header
				item(span = { GridItemSpan(2) }) {
					Text(
						text = "12 Black-Cat Startup Animations",
						color = Color.White,
						fontSize = 14.sp,
						fontWeight = FontWeight.SemiBold,
						modifier = Modifier.padding(top = 4.dp),
					)
				}

				items(StartupAnimationCatalog.entries, key = { it.id }) { entry ->
					val isSelected = entry.id == config.selectedAnimationId
					val isFav = entry.id in config.favoriteIds
					AnimationCard(
						entry = entry,
						isSelected = isSelected,
						isFavorite = isFav,
						onSelect = { prefs.setSelectedAnimation(entry.id) },
						onPreview = { previewEntry = entry },
						onToggleFavorite = { prefs.toggleFavorite(entry.id) },
					)
				}

				// Fine-grained toggles
				item(span = { GridItemSpan(2) }) {
					Column(
						modifier = Modifier
							.fillMaxWidth()
							.padding(top = 8.dp)
							.clip(RoundedCornerShape(20.dp))
							.background(StudioCard)
							.border(1.dp, StudioPurple.copy(alpha = 0.25f), RoundedCornerShape(20.dp))
							.padding(14.dp),
						verticalArrangement = Arrangement.spacedBy(8.dp),
					) {
						Text("Studio Options", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
						StudioToggle("Pair with App Icon", "Match animation automatically when icon changes", config.pairWithIcon) {
							prefs.setPairWithIcon(it)
						}
						StudioToggle("Show Title & Tagline", "Reveal YoMiTsu • Track • Read • Watch • Enjoy", config.showTitleTagline) {
							prefs.setShowTitleTagline(it)
						}
						StudioToggle("Purple Ambient Glow", "Soft neon radial glow behind mascot", config.showPurpleGlow) {
							prefs.setShowPurpleGlow(it)
						}
						StudioToggle("Sakura & Star Particles", "Floating petals and midnight stardust", config.showParticles) {
							prefs.setShowParticles(it)
						}
						StudioToggle("Subtle Chime Sound", "Optional soft tone on launch (off by default)", config.playChime) {
							prefs.setPlayChime(it)
						}
						StudioToggle("Cold-Start Only", "Skip animation when returning from background", config.coldStartOnly) {
							prefs.setColdStartOnly(it)
						}
						StudioToggle("Reduce Motion", "Shorter static reveal for accessibility", config.reduceMotion) {
							prefs.setReduceMotion(it)
						}
						StudioToggle("Battery-Saver Auto-Disable", "Instant startup when power saving is active", config.autoDisableBatterySaver) {
							prefs.setAutoDisableBatterySaver(it)
						}
					}
				}
			}
		}

		// Live full-screen preview overlay
		val running = previewEntry
		if (running != null) {
			StartupAnimationOverlay(
				animation = running,
				config = config,
				onFinished = { previewEntry = null },
			)
		}
	}
}

@Composable
private fun AnimationCard(
	entry: StartupAnimationEntry,
	isSelected: Boolean,
	isFavorite: Boolean,
	onSelect: () -> Unit,
	onPreview: () -> Unit,
	onToggleFavorite: () -> Unit,
) {
	val borderColor by animateColorAsState(
		targetValue = if (isSelected) StudioPurple else StudioPurple.copy(alpha = 0.2f),
		label = "animBorder",
	)
	Column(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(18.dp))
			.background(if (isSelected) StudioCardAlt else StudioCard)
			.border(if (isSelected) 2.dp else 1.dp, borderColor, RoundedCornerShape(18.dp))
			.clickable(onClick = onSelect)
			.padding(10.dp),
		verticalArrangement = Arrangement.spacedBy(8.dp),
	) {
		Row(verticalAlignment = Alignment.CenterVertically) {
			Image(
				painter = painterResource(entry.previewIconRes),
				contentDescription = entry.title,
				contentScale = ContentScale.Crop,
				modifier = Modifier
					.size(44.dp)
					.clip(RoundedCornerShape(12.dp)),
			)
			Spacer(Modifier.weight(1f))
			IconButton(
				onClick = onToggleFavorite,
				modifier = Modifier
					.size(28.dp)
					.background(StudioBg.copy(alpha = 0.65f), CircleShape),
			) {
				Icon(
					painter = painterResource(if (isFavorite) R.drawable.ic_heart else R.drawable.ic_heart_outline),
					contentDescription = "Favorite",
					tint = if (isFavorite) StudioSakura else StudioLavender,
					modifier = Modifier.size(14.dp),
				)
			}
		}
		Text(
			text = entry.title,
			color = if (isSelected) Color.White else StudioLavender,
			fontSize = 13.sp,
			fontWeight = FontWeight.Bold,
			maxLines = 1,
			overflow = TextOverflow.Ellipsis,
		)
		Text(
			text = entry.subtitle,
			color = StudioMuted,
			fontSize = 11.sp,
			maxLines = 2,
			overflow = TextOverflow.Ellipsis,
			lineHeight = 14.sp,
		)
		Row(
			modifier = Modifier.fillMaxWidth(),
			horizontalArrangement = Arrangement.SpaceBetween,
			verticalAlignment = Alignment.CenterVertically,
		) {
			Text(
				text = "${entry.baseDurationMs / 1000f}s" + if (entry.isLightweight) " • Fast" else "",
				color = if (isSelected) StudioSakura else StudioLavender.copy(alpha = 0.7f),
				fontSize = 10.sp,
				fontWeight = FontWeight.SemiBold,
			)
			Box(
				modifier = Modifier
					.clip(RoundedCornerShape(10.dp))
					.background(StudioPurple.copy(alpha = 0.25f))
					.clickable(onClick = onPreview)
					.padding(horizontal = 8.dp, vertical = 4.dp),
			) {
				Text("Play", color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
			}
		}
	}
}

@Composable
private fun StudioToggle(
	title: String,
	subtitle: String,
	checked: Boolean,
	onCheckedChange: (Boolean) -> Unit,
) {
	Row(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(12.dp))
			.background(StudioBg.copy(alpha = 0.45f))
			.padding(horizontal = 12.dp, vertical = 8.dp),
		verticalAlignment = Alignment.CenterVertically,
	) {
		Column(modifier = Modifier.weight(1f)) {
			Text(title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium)
			Text(subtitle, color = StudioMuted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
		}
		Spacer(Modifier.width(8.dp))
		Switch(
			checked = checked,
			onCheckedChange = onCheckedChange,
			colors = SwitchDefaults.colors(
				checkedThumbColor = Color.White,
				checkedTrackColor = StudioPurple,
				uncheckedTrackColor = StudioCardAlt,
			),
		)
	}
}
