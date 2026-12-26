package io.github.yomitsuapp.yomitsu.main.ui.portal

import android.content.Intent
import android.graphics.Color as AndroidColor
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.Window
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import androidx.fragment.app.DialogFragment
import androidx.fragment.app.FragmentManager
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.parsers.model.MediaDomain
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.prefs.MediaPanelStore
import io.github.yomitsuapp.yomitsu.scrobbling.common.ui.unified.UnifiedScrobblingActivity
import io.github.yomitsuapp.yomitsu.settings.panel.PanelKind
import io.github.yomitsuapp.yomitsu.settings.panel.PanelSettingsActivity
import io.github.yomitsuapp.yomitsu.settings.panel.PanelSettingsDelegate
import javax.inject.Inject
import kotlin.math.absoluteValue
import kotlin.math.sin

private data class PortalCardModel(
	val panel: PanelKind,
	val title: String,
	val badge: String,
	val description: String,
	val iconRes: Int,
	val accent: Color,
	val secondary: Color,
)

private val PortalModels = listOf(
	PortalCardModel(
		panel = PanelKind.COMIC,
		title = "YoMiTsu Comic",
		badge = "GENERAL • 18+",
		description = "Tile-decoded Webtoon & Manga reader with isolated General & 18+ sources.",
		iconRes = R.drawable.ic_neko_manga_companion,
		accent = Color(0xFF8B5CF6),
		secondary = Color(0xFFC4A7E7),
	),
	PortalCardModel(
		panel = PanelKind.NOVEL,
		title = "YoMiTsu Novel",
		badge = "TEXT READER • TTS",
		description = "Isolated novel library (NovelHall, Novgo, NovelBuddy, WTR-Lab, SonicMTL, ONE NOVEL).",
		iconRes = R.drawable.ic_neko_midnight_reader,
		accent = Color(0xFFA855F7),
		secondary = Color(0xFFF472B6),
	),
	PortalCardModel(
		panel = PanelKind.ANIME,
		title = "YoMiTsu Anime",
		badge = "MEDIA3 • SUBTITLES",
		description = "Dedicated Anime sources powered by native Media3 / ExoPlayer with server selection.",
		iconRes = R.drawable.ic_neko_night_streamer,
		accent = Color(0xFF38BDF8),
		secondary = Color(0xFF8B5CF6),
	),
	PortalCardModel(
		panel = PanelKind.DONGHUA,
		title = "YoMiTsu Donghua",
		badge = "ANIMEXIN • HD",
		description = "Chinese animation sources with dedicated episode player & quality controls.",
		iconRes = R.drawable.ic_neko_shrine_neko,
		accent = Color(0xFFF472B6),
		secondary = Color(0xFFC4A7E7),
	),
	PortalCardModel(
		panel = PanelKind.DRAMA,
		title = "YoMiTsu Drama",
		badge = "ASIAN DRAMAS",
		description = "K-Drama, C-Drama & J-Drama streaming catalogs isolated in their own panel.",
		iconRes = R.drawable.ic_neko_drama_night,
		accent = Color(0xFFF59E0B),
		secondary = Color(0xFF8B5CF6),
	),
	PortalCardModel(
		panel = PanelKind.TRACKING,
		title = "YoMiTsu Tracking",
		badge = "4 TRACKERS SYNCED",
		description = "Cross-media AniList, MyAnimeList, Kitsu & Shikimori progress & lists hub.",
		iconRes = R.drawable.ic_neko_portal_neko,
		accent = Color(0xFF34D399),
		secondary = Color(0xFF8B5CF6),
	),
)

@AndroidEntryPoint
class PortalSwitcherSheet : DialogFragment() {

	@Inject
	lateinit var mediaPanelStore: MediaPanelStore

	@Inject
	lateinit var panelSettingsDelegate: PanelSettingsDelegate

	var onPortalEntered: ((MediaDomain) -> Unit)? = null

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		setStyle(STYLE_NO_FRAME, android.R.style.Theme_Translucent_NoTitleBar)
	}

	override fun onCreateView(
		inflater: LayoutInflater,
		container: ViewGroup?,
		savedInstanceState: Bundle?,
	): View {
		dialog?.window?.apply {
			requestFeature(Window.FEATURE_NO_TITLE)
			setBackgroundDrawable(ColorDrawable(AndroidColor.TRANSPARENT))
			setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
		}
		return ComposeView(requireContext()).apply {
			setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
			setContent {
				MaterialTheme {
					PortalSwitcherScreen(
						initialDomain = mediaPanelStore.activeDomain.value,
						initialComic18Plus = panelSettingsDelegate.isComic18PlusFilterEnabled(),
						onComic18PlusChanged = { panelSettingsDelegate.setComic18PlusFilterEnabled(it) },
						onOpenPortal = { model ->
							val domain = model.panel.mediaDomain
							if (domain != null) {
								mediaPanelStore.select(domain)
								onPortalEntered?.invoke(domain)
							} else {
								startActivity(Intent(requireContext(), UnifiedScrobblingActivity::class.java))
							}
							dismissAllowingStateLoss()
						},
						onOpenPanelSettings = { panel ->
							startActivity(PanelSettingsActivity.newIntent(requireContext(), panel))
						},
						onClose = { dismissAllowingStateLoss() },
					)
				}
			}
		}
	}

	companion object {
		private const val TAG = "PortalSwitcherSheet"

		fun show(fm: FragmentManager, onPortalEntered: (MediaDomain) -> Unit) {
			if (fm.findFragmentByTag(TAG) != null) return
			PortalSwitcherSheet().apply {
				this.onPortalEntered = onPortalEntered
			}.show(fm, TAG)
		}
	}
}

@Composable
private fun PortalSwitcherScreen(
	initialDomain: MediaDomain,
	initialComic18Plus: Boolean,
	onComic18PlusChanged: (Boolean) -> Unit,
	onOpenPortal: (PortalCardModel) -> Unit,
	onOpenPanelSettings: (PanelKind) -> Unit,
	onClose: () -> Unit,
) {
	val initialIndex = remember(initialDomain) {
		PortalModels.indexOfFirst { it.panel.mediaDomain == initialDomain }.coerceAtLeast(0)
	}
	val pagerState = rememberPagerState(initialPage = initialIndex, pageCount = { PortalModels.size })
	var showAmbientParticles by remember { mutableStateOf(true) }
	var comic18Plus by remember { mutableStateOf(initialComic18Plus) }

	val infinite = rememberInfiniteTransition(label = "portalParticles")
	val particleTime by infinite.animateFloat(
		initialValue = 0f,
		targetValue = 1f,
		animationSpec = infiniteRepeatable(tween(9000, easing = LinearEasing), RepeatMode.Restart),
		label = "particleTime",
	)

	Box(
		modifier = Modifier
			.fillMaxSize()
			.background(Color(0xE80D0D12)),
	) {
		if (showAmbientParticles) {
			Canvas(modifier = Modifier.fillMaxSize()) {
				for (i in 0..22) {
					val x = (size.width * ((i * 0.073f + particleTime * 0.12f) % 1f))
					val y = (size.height * ((i * 0.119f + particleTime * (0.28f + (i % 3) * 0.08f)) % 1f))
					val alpha = 0.22f + 0.18f * sin((particleTime + i * 0.2f) * Math.PI * 2).toFloat().absoluteValue
					drawCircle(
						color = if (i % 3 == 0) Color(0xFFF472B6).copy(alpha = alpha)
						else Color(0xFFC4A7E7).copy(alpha = alpha),
						radius = 2.5f + (i % 4) * 1.6f,
						center = Offset(x, y),
					)
				}
			}
		}

		Column(
			modifier = Modifier
				.fillMaxSize()
				.padding(top = 48.dp, bottom = 32.dp),
			horizontalAlignment = Alignment.CenterHorizontally,
		) {
			// Header
			Row(
				modifier = Modifier
					.fillMaxWidth()
					.padding(horizontal = 20.dp),
				verticalAlignment = Alignment.CenterVertically,
				horizontalArrangement = Arrangement.SpaceBetween,
			) {
				Column {
					Text(
						text = "YOMITSU PORTALS",
						color = Color(0xFFF472B6),
						fontSize = 11.sp,
						fontWeight = FontWeight.Bold,
						letterSpacing = 1.4.sp,
					)
					Text(
						text = "Choose Your Realm",
						color = Color.White,
						fontSize = 24.sp,
						fontWeight = FontWeight.ExtraBold,
					)
				}
				IconButton(
					onClick = onClose,
					modifier = Modifier
						.size(40.dp)
						.background(Color(0xFF161324), CircleShape)
						.border(1.dp, Color(0xFF8B5CF6).copy(alpha = 0.45f), CircleShape),
				) {
					Icon(
						painter = painterResource(R.drawable.ic_cross),
						contentDescription = "Close",
						tint = Color.White,
						modifier = Modifier.size(18.dp),
					)
				}
			}

			Spacer(Modifier.height(20.dp))

			// Parallax HorizontalPager across the 6 specialized portals
			HorizontalPager(
				state = pagerState,
				contentPadding = PaddingValues(horizontal = 42.dp),
				pageSpacing = 16.dp,
				modifier = Modifier
					.fillMaxWidth()
					.weight(1f),
			) { page ->
				val model = PortalModels[page]
				val pageOffset = ((pagerState.currentPage - page) + pagerState.currentPageOffsetFraction).absoluteValue
				val scale = lerp(0.88f, 1.0f, (1f - pageOffset).coerceIn(0f, 1f))
				val alpha = lerp(0.65f, 1.0f, (1f - pageOffset).coerceIn(0f, 1f))

				Column(
					modifier = Modifier
						.fillMaxWidth()
						.graphicsLayer {
							scaleX = scale
							scaleY = scale
							this.alpha = alpha
						}
						.clip(RoundedCornerShape(30.dp))
						.background(
							Brush.verticalGradient(
								listOf(Color(0xFF1E1A30), Color(0xFF161324), Color(0xFF0F0D18)),
							),
						)
						.border(1.5.dp, model.accent.copy(alpha = 0.72f), RoundedCornerShape(30.dp))
						.clickable { onOpenPortal(model) }
						.padding(22.dp),
					horizontalAlignment = Alignment.CenterHorizontally,
					verticalArrangement = Arrangement.Center,
				) {
					Box(
						modifier = Modifier
							.size(120.dp)
							.clip(RoundedCornerShape(30.dp))
							.background(Color(0xFF0D0D12))
							.border(2.dp, model.accent, RoundedCornerShape(30.dp)),
					) {
						Image(
							painter = painterResource(model.iconRes),
							contentDescription = model.title,
							contentScale = ContentScale.Crop,
							modifier = Modifier.fillMaxSize(),
						)
					}
					Spacer(Modifier.height(18.dp))
					Box(
						modifier = Modifier
							.clip(RoundedCornerShape(10.dp))
							.background(model.accent.copy(alpha = 0.22f))
							.border(1.dp, model.accent.copy(alpha = 0.65f), RoundedCornerShape(10.dp))
							.padding(horizontal = 10.dp, vertical = 4.dp),
					) {
						Text(
							text = model.badge,
							color = Color.White,
							fontSize = 10.sp,
							fontWeight = FontWeight.Bold,
							letterSpacing = 0.8.sp,
						)
					}
					Spacer(Modifier.height(10.dp))
					Text(
						text = model.title,
						color = Color.White,
						fontSize = 24.sp,
						fontWeight = FontWeight.ExtraBold,
						textAlign = TextAlign.Center,
					)
					Spacer(Modifier.height(8.dp))
					Text(
						text = model.description,
						color = Color(0xFFC4A7E7),
						fontSize = 13.sp,
						textAlign = TextAlign.Center,
						lineHeight = 18.sp,
					)

					// Comic General / 18+ segmented pills
					if (model.panel == PanelKind.COMIC) {
						Spacer(Modifier.height(14.dp))
						Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
							FilterChip(
								selected = !comic18Plus,
								onClick = {
									comic18Plus = false
									onComic18PlusChanged(false)
								},
								label = { Text("General", fontSize = 12.sp, fontWeight = FontWeight.SemiBold) },
								colors = FilterChipDefaults.filterChipColors(
									containerColor = Color(0xFF0D0D12),
									labelColor = Color(0xFFC4A7E7),
									selectedContainerColor = Color(0xFF8B5CF6).copy(alpha = 0.35f),
									selectedLabelColor = Color.White,
								),
								border = FilterChipDefaults.filterChipBorder(
									enabled = true,
									selected = !comic18Plus,
									borderColor = Color(0xFF8B5CF6).copy(alpha = 0.4f),
									selectedBorderColor = Color(0xFF8B5CF6),
								),
							)
							FilterChip(
								selected = comic18Plus,
								onClick = {
									comic18Plus = true
									onComic18PlusChanged(true)
								},
								label = { Text("18+ NSFW", fontSize = 12.sp, fontWeight = FontWeight.SemiBold) },
								colors = FilterChipDefaults.filterChipColors(
									containerColor = Color(0xFF0D0D12),
									labelColor = Color(0xFFC4A7E7),
									selectedContainerColor = Color(0xFFF472B6).copy(alpha = 0.35f),
									selectedLabelColor = Color.White,
								),
								border = FilterChipDefaults.filterChipBorder(
									enabled = true,
									selected = comic18Plus,
									borderColor = Color(0xFFF472B6).copy(alpha = 0.4f),
									selectedBorderColor = Color(0xFFF472B6),
								),
							)
						}
					}

					Spacer(Modifier.height(18.dp))
					Button(
						onClick = { onOpenPortal(model) },
						colors = ButtonDefaults.buttonColors(containerColor = model.accent, contentColor = Color.White),
						shape = RoundedCornerShape(14.dp),
						modifier = Modifier.fillMaxWidth(),
					) {
						Text("Enter ${model.panel.name.lowercase().replaceFirstChar { it.uppercase() }} Portal", fontWeight = FontWeight.Bold)
					}
					Spacer(Modifier.height(8.dp))
					OutlinedButton(
						onClick = { onOpenPanelSettings(model.panel) },
						shape = RoundedCornerShape(14.dp),
						modifier = Modifier.fillMaxWidth(),
					) {
						Icon(
							painter = painterResource(R.drawable.ic_settings),
							contentDescription = null,
							tint = Color(0xFFC4A7E7),
							modifier = Modifier.size(16.dp),
						)
						Spacer(Modifier.width(6.dp))
						Text("${model.panel.name.lowercase().replaceFirstChar { it.uppercase() }} Settings", color = Color(0xFFC4A7E7), fontSize = 12.sp)
					}
				}
			}

			Spacer(Modifier.height(14.dp))

			// Pager indicator dots
			Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
				repeat(PortalModels.size) { index ->
					val active = pagerState.currentPage == index
					Box(
						modifier = Modifier
							.height(7.dp)
							.width(if (active) 24.dp else 7.dp)
							.clip(CircleShape)
							.background(if (active) PortalModels[index].accent else Color(0xFF4A4166)),
					)
				}
			}

			Spacer(Modifier.height(12.dp))

			// Toggleable ambient particles control
			Row(
				verticalAlignment = Alignment.CenterVertically,
				modifier = Modifier
					.clip(RoundedCornerShape(18.dp))
					.background(Color(0xFF161324))
					.border(1.dp, Color(0xFF8B5CF6).copy(alpha = 0.25f), RoundedCornerShape(18.dp))
					.padding(horizontal = 14.dp, vertical = 4.dp),
			) {
				Text("Ambient Sakura & Stars", color = Color(0xFFC4A7E7), fontSize = 12.sp)
				Spacer(Modifier.width(10.dp))
				Switch(
					checked = showAmbientParticles,
					onCheckedChange = { showAmbientParticles = it },
					colors = SwitchDefaults.colors(
						checkedThumbColor = Color.White,
						checkedTrackColor = Color(0xFF8B5CF6),
					),
				)
			}
		}
	}
}
