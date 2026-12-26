package io.github.yomitsuapp.yomitsu.main.ui.hub

import android.content.Intent
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import io.github.yomitsuapp.parsers.model.MediaDomain
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.core.db.MangaDatabase
import io.github.yomitsuapp.yomitsu.core.icons.AppIconManager
import io.github.yomitsuapp.yomitsu.core.prefs.MediaPanelStore
import io.github.yomitsuapp.yomitsu.discussion.ui.GlobalDiscussionActivity
import io.github.yomitsuapp.yomitsu.history.ui.HistoryActivity
import io.github.yomitsuapp.yomitsu.main.ui.MainActivity
import io.github.yomitsuapp.yomitsu.main.ui.portal.PortalSwitcherSheet
import io.github.yomitsuapp.yomitsu.scrobbling.common.ui.unified.UnifiedScrobblingActivity
import io.github.yomitsuapp.yomitsu.settings.SettingsActivity
import io.github.yomitsuapp.yomitsu.settings.panel.PanelKind
import io.github.yomitsuapp.yomitsu.settings.panel.PanelSettingsActivity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import javax.inject.Inject

private val HubBg = Color(0xFF0D0D12)
private val HubCard = Color(0xFF161324)
private val HubCardAlt = Color(0xFF1E1A30)
private val HubPurple = Color(0xFF8B5CF6)
private val HubLavender = Color(0xFFC4A7E7)
private val HubSakura = Color(0xFFF472B6)
private val HubMuted = Color(0xFFA59BBA)

private data class HubStatsSnapshot(
	val historyCount: Int = 0,
	val favouritesCount: Int = 0,
	val unreadSessions: Long = 0L,
)

private data class QuickPortal(
	val title: String,
	val panel: PanelKind,
	val iconRes: Int,
	val accent: Color,
)

private val QuickPortals = listOf(
	QuickPortal("Comic", PanelKind.COMIC, R.drawable.ic_neko_manga_companion, Color(0xFF8B5CF6)),
	QuickPortal("Novel", PanelKind.NOVEL, R.drawable.ic_neko_midnight_reader, Color(0xFFA855F7)),
	QuickPortal("Anime", PanelKind.ANIME, R.drawable.ic_neko_night_streamer, Color(0xFF38BDF8)),
	QuickPortal("Donghua", PanelKind.DONGHUA, R.drawable.ic_neko_shrine_neko, Color(0xFFF472B6)),
	QuickPortal("Drama", PanelKind.DRAMA, R.drawable.ic_neko_drama_night, Color(0xFFF59E0B)),
	QuickPortal("Tracking", PanelKind.TRACKING, R.drawable.ic_neko_portal_neko, Color(0xFF34D399)),
)

@AndroidEntryPoint
class YoMiTsuHubFragment : Fragment() {

	@Inject
	lateinit var appIconManager: AppIconManager

	@Inject
	lateinit var mediaPanelStore: MediaPanelStore

	@Inject
	lateinit var db: MangaDatabase

	override fun onCreateView(
		inflater: LayoutInflater,
		container: ViewGroup?,
		savedInstanceState: Bundle?,
	): View = ComposeView(requireContext()).apply {
		setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
		setContent {
			MaterialTheme {
				YoMiTsuHubScreen(
					appIconManager = appIconManager,
					db = db,
					onOpenHistory = { startActivity(Intent(requireContext(), HistoryActivity::class.java)) },
					onOpenStats = { (activity as? MainActivity)?.openNavTab(R.id.nav_stats) },
					onOpenDiscussion = { startActivity(Intent(requireContext(), GlobalDiscussionActivity::class.java)) },
					onOpenSettings = { startActivity(Intent(requireContext(), SettingsActivity::class.java)) },
					onOpenPortalSwitcher = {
						PortalSwitcherSheet.show(parentFragmentManager) { domain ->
							mediaPanelStore.select(domain)
							(activity as? MainActivity)?.openNavTab(R.id.nav_sources)
						}
					},
					onOpenPortal = { panel ->
						val domain = panel.mediaDomain
						if (domain != null) {
							mediaPanelStore.select(domain)
							(activity as? MainActivity)?.openNavTab(R.id.nav_sources)
						} else {
							startActivity(Intent(requireContext(), UnifiedScrobblingActivity::class.java))
						}
					},
					onOpenPanelSettings = { panel ->
						startActivity(PanelSettingsActivity.newIntent(requireContext(), panel))
					},
				)
			}
		}
	}
}

@Composable
private fun YoMiTsuHubScreen(
	appIconManager: AppIconManager,
	db: MangaDatabase,
	onOpenHistory: () -> Unit,
	onOpenStats: () -> Unit,
	onOpenDiscussion: () -> Unit,
	onOpenSettings: () -> Unit,
	onOpenPortalSwitcher: () -> Unit,
	onOpenPortal: (PanelKind) -> Unit,
	onOpenPanelSettings: (PanelKind) -> Unit,
) {
	val activeIcon by appIconManager.activeIcon.collectAsState()
	var stats by remember { mutableStateOf(HubStatsSnapshot()) }

	LaunchedEffect(Unit) {
		val loaded = withContext(Dispatchers.IO) {
			val hist = runCatching { db.getHistoryDao().getCount() }.getOrDefault(0)
			val favs = runCatching { db.getFavouritesDao().findAll().size }.getOrDefault(0)
			val sessions = runCatching {
				val earliest = db.getStatsDao().getEarliestSessionTimestamp() ?: 0L
				if (earliest > 0L) ((System.currentTimeMillis() - earliest) / 86_400_000L).coerceAtLeast(1L) else 0L
			}.getOrDefault(0L)
			HubStatsSnapshot(historyCount = hist, favouritesCount = favs, unreadSessions = sessions)
		}
		stats = loaded
	}

	Surface(modifier = Modifier.fillMaxSize(), color = HubBg) {
		LazyColumn(
			contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 124.dp),
			verticalArrangement = Arrangement.spacedBy(14.dp),
		) {
			// Brand Hero Card
			item {
				Row(
					modifier = Modifier
						.fillMaxWidth()
						.clip(RoundedCornerShape(26.dp))
						.background(Brush.linearGradient(listOf(HubCardAlt, HubCard, Color(0xFF23163D))))
						.border(1.dp, HubPurple.copy(alpha = 0.55f), RoundedCornerShape(26.dp))
						.clickable(onClick = onOpenPortalSwitcher)
						.padding(16.dp),
					verticalAlignment = Alignment.CenterVertically,
				) {
					Image(
						painter = painterResource(activeIcon.previewRes),
						contentDescription = "YoMiTsu",
						contentScale = ContentScale.Crop,
						modifier = Modifier
							.size(64.dp)
							.clip(RoundedCornerShape(18.dp))
							.border(1.5.dp, HubPurple, RoundedCornerShape(18.dp)),
					)
					Spacer(Modifier.width(14.dp))
					Column(modifier = Modifier.weight(1f)) {
						Text(
							text = "MIDNIGHT NEKO • v5.0.0",
							color = HubSakura,
							fontSize = 10.sp,
							fontWeight = FontWeight.Bold,
							letterSpacing = 1.sp,
						)
						Text(
							text = "YoMiTsu Hub",
							color = Color.White,
							fontSize = 22.sp,
							fontWeight = FontWeight.ExtraBold,
						)
						Text(
							text = "Track • Read • Watch • Enjoy",
							color = HubLavender,
							fontSize = 12.sp,
						)
					}
					Box(
						modifier = Modifier
							.clip(RoundedCornerShape(12.dp))
							.background(HubPurple)
							.padding(horizontal = 10.dp, vertical = 6.dp),
					) {
						Text("Portals", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
					}
				}
			}

			// Live Combined Snapshot Strip
			item {
				Row(
					modifier = Modifier.fillMaxWidth(),
					horizontalArrangement = Arrangement.spacedBy(10.dp),
				) {
					MetricPill("${stats.historyCount}", "In History", HubPurple, Modifier.weight(1f))
					MetricPill("${stats.favouritesCount}", "Saved Titles", HubLavender, Modifier.weight(1f))
					MetricPill("${stats.unreadSessions}d", "Active Span", HubSakura, Modifier.weight(1f))
				}
			}

			// 4 Primary Main YoMiTsu Panel Cards (2x2)
			item {
				Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
					Text(
						text = "MAIN HUB",
						color = HubMuted,
						fontSize = 11.sp,
						fontWeight = FontWeight.Bold,
						letterSpacing = 1.1.sp,
					)
					Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
						PrimaryHubCard(
							title = "Global History",
							subtitle = "Unified read & watch timeline",
							iconRes = R.drawable.ic_neko_book_heart,
							accent = HubPurple,
							onClick = onOpenHistory,
							modifier = Modifier.weight(1f),
						)
						PrimaryHubCard(
							title = "Global Statistics",
							subtitle = "Hours, completed & streaks",
							iconRes = R.drawable.ic_neko_scholar_neko,
							accent = Color(0xFF34D399),
							onClick = onOpenStats,
							modifier = Modifier.weight(1f),
						)
					}
					Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
						PrimaryHubCard(
							title = "Global Discussion",
							subtitle = "Lounge, threads & Discord sync",
							iconRes = R.drawable.ic_neko_lo_fi_neko,
							accent = Color(0xFF38BDF8),
							onClick = onOpenDiscussion,
							modifier = Modifier.weight(1f),
						)
						PrimaryHubCard(
							title = "Global Settings",
							subtitle = "Icons, animations, nav & OTA",
							iconRes = R.drawable.ic_neko_yomitsu_crest,
							accent = HubSakura,
							onClick = onOpenSettings,
							modifier = Modifier.weight(1f),
						)
					}
				}
			}

			// 6 Isolated Portals Quick Access Row
			item {
				Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
					Row(
						modifier = Modifier.fillMaxWidth(),
						horizontalArrangement = Arrangement.SpaceBetween,
						verticalAlignment = Alignment.CenterVertically,
					) {
						Text(
							text = "6 SPECIALIZED PORTALS",
							color = HubMuted,
							fontSize = 11.sp,
							fontWeight = FontWeight.Bold,
							letterSpacing = 1.1.sp,
						)
						Text(
							text = "Swipe Switcher →",
							color = HubPurple,
							fontSize = 11.sp,
							fontWeight = FontWeight.SemiBold,
							modifier = Modifier.clickable(onClick = onOpenPortalSwitcher),
						)
					}
					LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
						items(QuickPortals, key = { it.panel.id }) { portal ->
							Column(
								modifier = Modifier
									.width(106.dp)
									.clip(RoundedCornerShape(18.dp))
									.background(HubCard)
									.border(1.dp, portal.accent.copy(alpha = 0.35f), RoundedCornerShape(18.dp))
									.clickable { onOpenPortal(portal.panel) }
									.padding(10.dp),
								horizontalAlignment = Alignment.CenterHorizontally,
							) {
								Image(
									painter = painterResource(portal.iconRes),
									contentDescription = portal.title,
									contentScale = ContentScale.Crop,
									modifier = Modifier
										.size(48.dp)
										.clip(RoundedCornerShape(14.dp)),
								)
								Spacer(Modifier.height(6.dp))
								Text(
									text = portal.title,
									color = Color.White,
									fontSize = 12.sp,
									fontWeight = FontWeight.SemiBold,
									maxLines = 1,
									overflow = TextOverflow.Ellipsis,
								)
								Spacer(Modifier.height(4.dp))
								Text(
									text = "Settings",
									color = portal.accent,
									fontSize = 10.sp,
									fontWeight = FontWeight.Medium,
									modifier = Modifier
										.clip(RoundedCornerShape(8.dp))
										.clickable { onOpenPanelSettings(portal.panel) }
										.padding(horizontal = 6.dp, vertical = 2.dp),
								)
							}
						}
					}
				}
			}
		}
	}
}

@Composable
private fun MetricPill(value: String, label: String, accent: Color, modifier: Modifier = Modifier) {
	Column(
		modifier = modifier
			.clip(RoundedCornerShape(16.dp))
			.background(HubCard)
			.border(1.dp, accent.copy(alpha = 0.25f), RoundedCornerShape(16.dp))
			.padding(vertical = 10.dp, horizontal = 8.dp),
		horizontalAlignment = Alignment.CenterHorizontally,
	) {
		Text(value, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.ExtraBold)
		Text(label, color = HubMuted, fontSize = 10.sp, maxLines = 1)
	}
}

@Composable
private fun PrimaryHubCard(
	title: String,
	subtitle: String,
	iconRes: Int,
	accent: Color,
	onClick: () -> Unit,
	modifier: Modifier = Modifier,
) {
	Column(
		modifier = modifier
			.clip(RoundedCornerShape(22.dp))
			.background(HubCard)
			.border(1.dp, accent.copy(alpha = 0.35f), RoundedCornerShape(22.dp))
			.clickable(onClick = onClick)
			.padding(14.dp),
		verticalArrangement = Arrangement.spacedBy(8.dp),
	) {
		Image(
			painter = painterResource(iconRes),
			contentDescription = title,
			contentScale = ContentScale.Crop,
			modifier = Modifier
				.size(44.dp)
				.clip(RoundedCornerShape(14.dp))
				.border(1.dp, accent.copy(alpha = 0.6f), RoundedCornerShape(14.dp)),
		)
		Text(
			text = title,
			color = Color.White,
			fontSize = 14.sp,
			fontWeight = FontWeight.Bold,
			maxLines = 1,
			overflow = TextOverflow.Ellipsis,
		)
		Text(
			text = subtitle,
			color = HubMuted,
			fontSize = 11.sp,
			lineHeight = 14.sp,
			maxLines = 2,
			overflow = TextOverflow.Ellipsis,
		)
	}
}
