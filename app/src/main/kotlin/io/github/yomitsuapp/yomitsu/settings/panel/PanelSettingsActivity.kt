package io.github.yomitsuapp.yomitsu.settings.panel

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.compose.setContent
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dagger.hilt.android.AndroidEntryPoint
import io.github.yomitsuapp.yomitsu.R
import io.github.yomitsuapp.yomitsu.scrobbling.common.ui.unified.UnifiedScrobblingActivity
import io.github.yomitsuapp.yomitsu.settings.SettingsActivity
import javax.inject.Inject

private val PsBg = Color(0xFF0D0D12)
private val PsCard = Color(0xFF161324)
private val PsCardAlt = Color(0xFF1E1A30)
private val PsPurple = Color(0xFF8B5CF6)
private val PsLavender = Color(0xFFC4A7E7)
private val PsSakura = Color(0xFFF472B6)
private val PsMuted = Color(0xFFA59BBA)

@AndroidEntryPoint
class PanelSettingsActivity : AppCompatActivity() {

	@Inject
	lateinit var delegate: PanelSettingsDelegate

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		val panel = PanelKind.fromId(intent.getStringExtra(EXTRA_PANEL_ID))
		setContent {
			MaterialTheme {
				PanelSettingsScreen(
					panel = panel,
					delegate = delegate,
					onBack = { finish() },
					onOpenGlobalSettings = { startActivity(Intent(this, SettingsActivity::class.java)) },
					onOpenTrackerHub = { startActivity(Intent(this, UnifiedScrobblingActivity::class.java)) },
				)
			}
		}
	}

	companion object {
		const val EXTRA_PANEL_ID = "extra_panel_id"

		fun newIntent(context: Context, panel: PanelKind): Intent =
			Intent(context, PanelSettingsActivity::class.java).putExtra(EXTRA_PANEL_ID, panel.id)
	}
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PanelSettingsScreen(
	panel: PanelKind,
	delegate: PanelSettingsDelegate,
	onBack: () -> Unit,
	onOpenGlobalSettings: () -> Unit,
	onOpenTrackerHub: () -> Unit,
) {
	val context = LocalContext.current
	val iconRes = when (panel) {
		PanelKind.COMIC -> R.drawable.ic_neko_manga_companion
		PanelKind.NOVEL -> R.drawable.ic_neko_midnight_reader
		PanelKind.ANIME -> R.drawable.ic_neko_night_streamer
		PanelKind.DONGHUA -> R.drawable.ic_neko_shrine_neko
		PanelKind.DRAMA -> R.drawable.ic_neko_drama_night
		PanelKind.TRACKING -> R.drawable.ic_neko_portal_neko
	}

	Scaffold(
		containerColor = PsBg,
		topBar = {
			TopAppBar(
				title = {
					Row(verticalAlignment = Alignment.CenterVertically) {
						Image(
							painter = painterResource(iconRes),
							contentDescription = panel.title,
							contentScale = ContentScale.Crop,
							modifier = Modifier
								.size(30.dp)
								.clip(RoundedCornerShape(8.dp)),
						)
						Spacer(Modifier.width(10.dp))
						Column {
							Text("${panel.title} Settings", color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold)
							Text("Isolated store: ${panel.prefsName}", color = PsMuted, fontSize = 11.sp)
						}
					}
				},
				navigationIcon = {
					IconButton(onClick = onBack) {
						Icon(
							painter = painterResource(R.drawable.ic_text_back),
							contentDescription = "Back",
							tint = Color.White,
						)
					}
				},
				colors = TopAppBarDefaults.topAppBarColors(containerColor = PsBg),
			)
		},
	) { padding ->
		LazyColumn(
			modifier = Modifier
				.fillMaxSize()
				.padding(padding),
			contentPadding = PaddingValues(16.dp),
			verticalArrangement = Arrangement.spacedBy(12.dp),
		) {
			item {
				when (panel) {
					PanelKind.COMIC -> ComicPanelSection(delegate)
					PanelKind.NOVEL -> NovelPanelSection(delegate)
					PanelKind.ANIME, PanelKind.DONGHUA, PanelKind.DRAMA -> VideoPanelSection(panel, delegate)
					PanelKind.TRACKING -> TrackingPanelSection(delegate, onOpenTrackerHub)
				}
			}

			item {
				Button(
					onClick = onOpenGlobalSettings,
					colors = ButtonDefaults.buttonColors(containerColor = PsCardAlt, contentColor = PsLavender),
					shape = RoundedCornerShape(14.dp),
					modifier = Modifier
						.fillMaxWidth()
						.border(1.dp, PsPurple.copy(alpha = 0.4f), RoundedCornerShape(14.dp)),
				) {
					Text("Open Global YoMiTsu Settings", fontWeight = FontWeight.SemiBold)
				}
			}

			item {
				Text(
					text = "Changes here are isolated to ${panel.title} (${panel.prefsName}.xml) and never alter other panels.",
					color = PsMuted,
					fontSize = 11.sp,
					modifier = Modifier.padding(horizontal = 4.dp),
				)
			}
			item {
				Spacer(Modifier.height(12.dp))
			}
		}
	}
}

@Composable
private fun ComicPanelSection(delegate: PanelSettingsDelegate) {
	var show18Plus by remember { mutableStateOf(delegate.getBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_SHOW_18_PLUS, false)) }
	var readerMode by remember { mutableStateOf(delegate.getString(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_READER_MODE, "Webtoon")) }
	var twoPage by remember { mutableStateOf(delegate.getBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_TWO_PAGE_LANDSCAPE, true)) }
	var colorCorrection by remember { mutableStateOf(delegate.getBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_COLOR_CORRECTION, false)) }
	var cbzOffline by remember { mutableStateOf(delegate.getBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_CBZ_OFFLINE, true)) }

	SettingsGroupCard(title = "Comic Sources & Filters") {
		PanelSwitch("Show 18+ Sources", "Toggle isolated NSFW comic sources", show18Plus) {
			show18Plus = it
			delegate.putBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_SHOW_18_PLUS, it)
		}
	}
	Spacer(Modifier.height(12.dp))
	SettingsGroupCard(title = "Comic Reader Mode") {
		ChipGroupSelector(
			options = listOf("Webtoon", "Standard", "RTL", "Vertical"),
			selected = readerMode,
			onSelect = {
				readerMode = it
				delegate.putString(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_READER_MODE, it)
			},
		)
		PanelSwitch("Two-Page Landscape", "Display side-by-side spreads in landscape", twoPage) {
			twoPage = it
			delegate.putBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_TWO_PAGE_LANDSCAPE, it)
		}
		PanelSwitch("Color Correction", "Apply panel brightness & contrast tuning", colorCorrection) {
			colorCorrection = it
			delegate.putBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_COLOR_CORRECTION, it)
		}
		PanelSwitch("Offline CBZ Downloads", "Store downloaded chapters as portable CBZ archives", cbzOffline) {
			cbzOffline = it
			delegate.putBoolean(PanelKind.COMIC, PanelSettingsDelegate.KEY_COMIC_CBZ_OFFLINE, it)
		}
	}
}

@Composable
private fun NovelPanelSection(delegate: PanelSettingsDelegate) {
	var fontFamily by remember { mutableStateOf(delegate.getString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_FONT_FAMILY, "Serif")) }
	var fontSize by remember { mutableFloatStateOf(delegate.getFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_FONT_SIZE, 18f)) }
	var lineSpacing by remember { mutableFloatStateOf(delegate.getFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_LINE_SPACING, 1.5f)) }
	var theme by remember { mutableStateOf(delegate.getString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_THEME, "Midnight")) }
	var ttsVoice by remember { mutableStateOf(delegate.getString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_TTS_VOICE, "System Default")) }
	var ttsSpeed by remember { mutableFloatStateOf(delegate.getFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_TTS_SPEED, 1.0f)) }

	SettingsGroupCard(title = "Typography & Reader Theme") {
		Text("Font Family", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("Serif", "Sans", "Mono", "Bookerly"), fontFamily) {
			fontFamily = it
			delegate.putString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_FONT_FAMILY, it)
		}
		Text("Reader Theme", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("Midnight", "Sepia", "AMOLED", "Paper"), theme) {
			theme = it
			delegate.putString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_THEME, it)
		}
		PanelSlider("Text Size", "${fontSize.toInt()} sp", fontSize, 12f..30f) {
			fontSize = it
			delegate.putFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_FONT_SIZE, it)
		}
		PanelSlider("Line Spacing", "${"%.1f".format(lineSpacing)}x", lineSpacing, 1.1f..2.2f) {
			lineSpacing = it
			delegate.putFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_LINE_SPACING, it)
		}
	}
	Spacer(Modifier.height(12.dp))
	SettingsGroupCard(title = "Read Aloud (TTS)") {
		Text("Voice Profile", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("System Default", "Neural", "Calm"), ttsVoice) {
			ttsVoice = it
			delegate.putString(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_TTS_VOICE, it)
		}
		PanelSlider("Speech Rate", "${"%.1f".format(ttsSpeed)}x", ttsSpeed, 0.5f..2.5f) {
			ttsSpeed = it
			delegate.putFloat(PanelKind.NOVEL, PanelSettingsDelegate.KEY_NOVEL_TTS_SPEED, it)
		}
	}
}

@Composable
private fun VideoPanelSection(panel: PanelKind, delegate: PanelSettingsDelegate) {
	var quality by remember { mutableStateOf(delegate.getString(panel, PanelSettingsDelegate.KEY_VIDEO_DEFAULT_QUALITY, "1080p")) }
	var subLang by remember { mutableStateOf(delegate.getString(panel, PanelSettingsDelegate.KEY_VIDEO_SUBTITLE_LANG, "English")) }
	var subStyle by remember { mutableStateOf(delegate.getString(panel, PanelSettingsDelegate.KEY_VIDEO_SUBTITLE_STYLE, "Outlined")) }
	var gestures by remember { mutableStateOf(delegate.getBoolean(panel, PanelSettingsDelegate.KEY_VIDEO_GESTURES, true)) }
	var folder by remember { mutableStateOf(delegate.getString(panel, PanelSettingsDelegate.KEY_VIDEO_DOWNLOAD_FOLDER, "Movies/YoMiTsu/${panel.id}")) }
	val context = LocalContext.current

	SettingsGroupCard(title = "${panel.title} Playback (Media3)") {
		Text("Default Stream Quality", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("Auto", "1080p", "720p", "480p"), quality) {
			quality = it
			delegate.putString(panel, PanelSettingsDelegate.KEY_VIDEO_DEFAULT_QUALITY, it)
		}
		Text("Subtitle Language", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("English", "Japanese", "Chinese", "Off"), subLang) {
			subLang = it
			delegate.putString(panel, PanelSettingsDelegate.KEY_VIDEO_SUBTITLE_LANG, it)
		}
		Text("Subtitle Styling", color = PsLavender, fontSize = 12.sp, fontWeight = FontWeight.Medium)
		ChipGroupSelector(listOf("Outlined", "Boxed", "Yellow"), subStyle) {
			subStyle = it
			delegate.putString(panel, PanelSettingsDelegate.KEY_VIDEO_SUBTITLE_STYLE, it)
		}
		PanelSwitch("Player Gesture Controls", "Swipe volume, brightness & double-tap seek", gestures) {
			gestures = it
			delegate.putBoolean(panel, PanelSettingsDelegate.KEY_VIDEO_GESTURES, it)
		}
		Row(
			modifier = Modifier
				.fillMaxWidth()
				.clip(RoundedCornerShape(12.dp))
				.background(PsBg.copy(alpha = 0.55f))
				.clickable {
					Toast.makeText(context, "Download directory: $folder", Toast.LENGTH_SHORT).show()
				}
				.padding(12.dp),
			verticalAlignment = Alignment.CenterVertically,
		) {
			Column(modifier = Modifier.weight(1f)) {
				Text("Video Download Folder", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium)
				Text(folder, color = PsMuted, fontSize = 11.sp)
			}
		}
	}
}

@Composable
private fun TrackingPanelSection(delegate: PanelSettingsDelegate, onOpenTrackerHub: () -> Unit) {
	var autoSync by remember { mutableStateOf(delegate.getBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_AUTO_SYNC, true)) }
	var anilist by remember { mutableStateOf(delegate.getBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_ANILIST, true)) }
	var mal by remember { mutableStateOf(delegate.getBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_MAL, true)) }
	var kitsu by remember { mutableStateOf(delegate.getBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_KITSU, true)) }
	var shikimori by remember { mutableStateOf(delegate.getBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_SHIKIMORI, true)) }

	SettingsGroupCard(title = "Cross-Media Tracker Accounts") {
		PanelSwitch("Auto-Sync Progress", "Update linked services after chapters or episodes", autoSync) {
			autoSync = it
			delegate.putBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_AUTO_SYNC, it)
		}
		PanelSwitch("AniList", "Anime, Donghua, Manga & Light Novels", anilist) {
			anilist = it
			delegate.putBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_ANILIST, it)
		}
		PanelSwitch("MyAnimeList (MAL)", "Anime & Manga database sync", mal) {
			mal = it
			delegate.putBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_MAL, it)
		}
		PanelSwitch("Kitsu", "Community tracker sync (kitsu.io)", kitsu) {
			kitsu = it
			delegate.putBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_KITSU, it)
		}
		PanelSwitch("Shikimori", "Russian & global tracker sync", shikimori) {
			shikimori = it
			delegate.putBoolean(PanelKind.TRACKING, PanelSettingsDelegate.KEY_TRACK_SHIKIMORI, it)
		}
		Button(
			onClick = onOpenTrackerHub,
			colors = ButtonDefaults.buttonColors(containerColor = PsPurple, contentColor = Color.White),
			shape = RoundedCornerShape(14.dp),
			modifier = Modifier.fillMaxWidth(),
		) {
			Text("Open Tracker Hub & Accounts", fontWeight = FontWeight.Bold)
		}
	}
}

@Composable
private fun SettingsGroupCard(
	title: String,
	content: @Composable () -> Unit,
) {
	Column(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(20.dp))
			.background(PsCard)
			.border(1.dp, PsPurple.copy(alpha = 0.28f), RoundedCornerShape(20.dp))
			.padding(14.dp),
		verticalArrangement = Arrangement.spacedBy(10.dp),
	) {
		Text(title, color = PsSakura, fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.8.sp)
		content()
	}
}

@Composable
private fun PanelSwitch(
	title: String,
	subtitle: String,
	checked: Boolean,
	onCheckedChange: (Boolean) -> Unit,
) {
	Row(
		modifier = Modifier
			.fillMaxWidth()
			.clip(RoundedCornerShape(12.dp))
			.background(PsBg.copy(alpha = 0.45f))
			.padding(horizontal = 12.dp, vertical = 8.dp),
		verticalAlignment = Alignment.CenterVertically,
	) {
		Column(modifier = Modifier.weight(1f)) {
			Text(title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium)
			Text(subtitle, color = PsMuted, fontSize = 11.sp)
		}
		Switch(
			checked = checked,
			onCheckedChange = onCheckedChange,
			colors = SwitchDefaults.colors(
				checkedThumbColor = Color.White,
				checkedTrackColor = PsPurple,
				uncheckedTrackColor = PsCardAlt,
			),
		)
	}
}

@Composable
private fun ChipGroupSelector(
	options: List<String>,
	selected: String,
	onSelect: (String) -> Unit,
) {
	Row(
		modifier = Modifier.fillMaxWidth(),
		horizontalArrangement = Arrangement.spacedBy(6.dp),
	) {
		options.forEach { option ->
			val isSelected = option == selected
			FilterChip(
				selected = isSelected,
				onClick = { onSelect(option) },
				label = { Text(option, fontSize = 11.sp, maxLines = 1) },
				colors = FilterChipDefaults.filterChipColors(
					containerColor = PsBg.copy(alpha = 0.6f),
					labelColor = PsLavender,
					selectedContainerColor = PsPurple.copy(alpha = 0.34f),
					selectedLabelColor = Color.White,
				),
				border = FilterChipDefaults.filterChipBorder(
					enabled = true,
					selected = isSelected,
					borderColor = PsPurple.copy(alpha = 0.3f),
					selectedBorderColor = PsPurple,
				),
			)
		}
	}
}

@Composable
private fun PanelSlider(
	title: String,
	valueLabel: String,
	value: Float,
	range: ClosedFloatingPointRange<Float>,
	onValueChange: (Float) -> Unit,
) {
	Column {
		Row(
			modifier = Modifier.fillMaxWidth(),
			horizontalArrangement = Arrangement.SpaceBetween,
		) {
			Text(title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium)
			Text(valueLabel, color = PsSakura, fontSize = 12.sp, fontWeight = FontWeight.Bold)
		}
		Slider(
			value = value,
			onValueChange = onValueChange,
			valueRange = range,
			colors = SliderDefaults.colors(
				thumbColor = PsPurple,
				activeTrackColor = PsPurple,
				inactiveTrackColor = PsCardAlt,
			),
		)
	}
}
