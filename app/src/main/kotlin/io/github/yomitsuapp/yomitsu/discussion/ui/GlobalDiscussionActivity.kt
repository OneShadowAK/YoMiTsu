package io.github.yomitsuapp.yomitsu.discussion.ui

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.compose.setContent
import androidx.appcompat.app.AppCompatActivity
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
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
import io.github.yomitsuapp.yomitsu.core.auth.OAuthManager
import io.github.yomitsuapp.yomitsu.core.auth.OAuthProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import javax.inject.Inject

private val Dbg = Color(0xFF0D0D12)
private val DCard = Color(0xFF161324)
private val DCardAlt = Color(0xFF1E1A30)
private val DPurple = Color(0xFF8B5CF6)
private val DLavender = Color(0xFFC4A7E7)
private val DSakura = Color(0xFFF472B6)
private val DDiscord = Color(0xFF5865F2)
private val DMuted = Color(0xFFA59BBA)

data class DiscussionMessage(
	val id: String,
	val author: String,
	val body: String,
	val timestamp: String,
	val parentId: String? = null,
	val fromDiscord: Boolean = false,
	val avatarRes: Int = R.drawable.ic_neko_digital_neko,
	val url: String? = null,
)

@AndroidEntryPoint
class GlobalDiscussionActivity : AppCompatActivity() {

	@Inject
	lateinit var oAuthManager: OAuthManager

	override fun onCreate(savedInstanceState: Bundle?) {
		super.onCreate(savedInstanceState)
		setContent {
			MaterialTheme {
				GlobalDiscussionScreen(
					oAuthManager = oAuthManager,
					onBack = { finish() },
					onSignIn = { provider ->
						val started = oAuthManager.launchSignIn(this, provider)
						if (!started) {
							Toast.makeText(
								this,
								"${provider.displayName} OAuth client ID is not configured in local.properties yet.",
								Toast.LENGTH_LONG,
							).show()
						}
					},
					onOpenExternal = { url ->
						runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
					},
				)
			}
		}
	}
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GlobalDiscussionScreen(
	oAuthManager: OAuthManager,
	onBack: () -> Unit,
	onSignIn: (OAuthProvider) -> Unit,
	onOpenExternal: (String) -> Unit,
) {
	val context = LocalContext.current
	val messages = remember { mutableStateListOf<DiscussionMessage>() }
	var draft by remember { mutableStateOf("") }
	var replyingTo by remember { mutableStateOf<DiscussionMessage?>(null) }
	var statusNote by remember { mutableStateOf("Syncing GitHub Discussions (YoMitsuApp/yomitsu-discussion)…") }
	val session = remember { oAuthManager.session.value }

	LaunchedEffect(Unit) {
		val fetched = withContext(Dispatchers.IO) {
			fetchGitHubDiscussionFeed()
		}
		messages.clear()
		if (fetched.isNotEmpty()) {
			messages.addAll(fetched)
			statusNote = "Live feed from YoMitsuApp/yomitsu-discussion • Discord bridge ready"
		} else {
			messages.addAll(
				listOf(
					DiscussionMessage(
						id = "local_welcome",
						author = "YoMiTsu Bot",
						body = "Welcome to Global Lounge! Sign in with GitHub or Google, or post replies locally while GitHub/Discord bridge tokens are configured.",
						timestamp = "Pinned",
						fromDiscord = false,
						avatarRes = R.drawable.ic_neko_digital_neko,
					),
					DiscussionMessage(
						id = "local_discord_preview",
						author = "Midnight Neko",
						body = "Messages mirrored from the linked Discord community channel render here with the Discord badge once webhook/bot sync is enabled.",
						timestamp = "Bridge Ready",
						fromDiscord = true,
						avatarRes = R.drawable.ic_neko_lo_fi_neko,
					),
				),
			)
			statusNote = "Connected offline • Tap GitHub/Telegram below for live community"
		}
	}

	Scaffold(
		containerColor = Dbg,
		topBar = {
			TopAppBar(
				title = {
					Column {
						Text("Global Discussion", color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold)
						Text(statusNote, color = DMuted, fontSize = 10.sp, maxLines = 1)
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
				colors = TopAppBarDefaults.topAppBarColors(containerColor = Dbg),
			)
		},
	) { padding ->
		Column(
			modifier = Modifier
				.fillMaxSize()
				.padding(padding),
		) {
			// OAuth + Community links strip
			Row(
				modifier = Modifier
					.fillMaxWidth()
					.padding(horizontal = 16.dp, vertical = 6.dp),
				horizontalArrangement = Arrangement.spacedBy(8.dp),
				verticalAlignment = Alignment.CenterVertically,
			) {
				if (session == null) {
					ActionChip("GitHub Login", DPurple) { onSignIn(OAuthProvider.GITHUB) }
					ActionChip("Google Login", DSakura) { onSignIn(OAuthProvider.GOOGLE) }
				} else {
					ActionChip("Signed in: ${session.displayName}", Color(0xFF34D399)) {}
				}
				Spacer(Modifier.weight(1f))
				ActionChip("Telegram", Color(0xFF38BDF8)) {
					onOpenExternal("https://t.me/+QL-ESawMITQ0M2I1")
				}
			}

			// Nested thread feed
			LazyColumn(
				modifier = Modifier
					.fillMaxWidth()
					.weight(1f),
				contentPadding = PaddingValues(16.dp),
				verticalArrangement = Arrangement.spacedBy(10.dp),
			) {
				items(messages, key = { it.id }) { msg ->
					DiscussionCard(
						msg = msg,
						isReply = msg.parentId != null,
						onReply = { replyingTo = msg },
						onOpenUrl = msg.url?.let { u -> { onOpenExternal(u) } },
					)
				}
			}

			// Reply-to pill + composer
			Column(
				modifier = Modifier
					.fillMaxWidth()
					.background(DCard)
					.border(1.dp, DPurple.copy(alpha = 0.28f))
					.padding(12.dp),
			) {
				replyingTo?.let { target ->
					Row(
						modifier = Modifier
							.fillMaxWidth()
							.padding(bottom = 6.dp)
							.clip(RoundedCornerShape(10.dp))
							.background(DCardAlt)
							.padding(horizontal = 10.dp, vertical = 4.dp),
						verticalAlignment = Alignment.CenterVertically,
					) {
						Text("Replying to @${target.author}", color = DLavender, fontSize = 11.sp, modifier = Modifier.weight(1f))
						Text(
							"Cancel",
							color = DSakura,
							fontSize = 11.sp,
							fontWeight = FontWeight.Bold,
							modifier = Modifier.clickable { replyingTo = null },
						)
					}
				}
				Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
					OutlinedTextField(
						value = draft,
						onValueChange = { draft = it },
						placeholder = { Text("Share in Global Lounge…", color = DMuted, fontSize = 13.sp) },
						singleLine = false,
						maxLines = 3,
						colors = OutlinedTextFieldDefaults.colors(
							focusedBorderColor = DPurple,
							unfocusedBorderColor = DPurple.copy(alpha = 0.3f),
							focusedTextColor = Color.White,
							unfocusedTextColor = Color.White,
							focusedContainerColor = Dbg,
							unfocusedContainerColor = Dbg,
						),
						shape = RoundedCornerShape(16.dp),
						modifier = Modifier.weight(1f),
					)
					Button(
						onClick = {
							val text = draft.trim()
							if (text.isEmpty()) return@Button
							messages.add(
								DiscussionMessage(
									id = "local_${System.currentTimeMillis()}",
									author = session?.displayName ?: "You (Local)",
									body = text,
									timestamp = "Just now",
									parentId = replyingTo?.id,
									fromDiscord = false,
									avatarRes = R.drawable.ic_neko_moonlight_dream,
								),
							)
							draft = ""
							replyingTo = null
							Toast.makeText(
								context,
								"Posted to lounge. Connect GitHub/Discord tokens for live server broadcast.",
								Toast.LENGTH_SHORT,
							).show()
						},
						colors = ButtonDefaults.buttonColors(containerColor = DPurple, contentColor = Color.White),
						shape = RoundedCornerShape(14.dp),
					) {
						Text("Send", fontWeight = FontWeight.Bold)
					}
				}
			}
		}
	}
}

@Composable
private fun ActionChip(label: String, accent: Color, onClick: () -> Unit) {
	Box(
		modifier = Modifier
			.clip(RoundedCornerShape(12.dp))
			.background(accent.copy(alpha = 0.22f))
			.border(1.dp, accent.copy(alpha = 0.7f), RoundedCornerShape(12.dp))
			.clickable(onClick = onClick)
			.padding(horizontal = 10.dp, vertical = 6.dp),
	) {
		Text(label, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
	}
}

@Composable
private fun DiscussionCard(
	msg: DiscussionMessage,
	isReply: Boolean,
	onReply: () -> Unit,
	onOpenUrl: (() -> Unit)?,
) {
	Column(
		modifier = Modifier
			.fillMaxWidth()
			.padding(start = if (isReply) 22.dp else 0.dp)
			.clip(RoundedCornerShape(18.dp))
			.background(DCard)
			.border(1.dp, if (msg.fromDiscord) DDiscord.copy(alpha = 0.5f) else DPurple.copy(alpha = 0.25f), RoundedCornerShape(18.dp))
			.padding(12.dp),
		verticalArrangement = Arrangement.spacedBy(6.dp),
	) {
		Row(verticalAlignment = Alignment.CenterVertically) {
			Image(
				painter = painterResource(msg.avatarRes),
				contentDescription = msg.author,
				contentScale = ContentScale.Crop,
				modifier = Modifier
					.size(30.dp)
					.clip(CircleShape),
			)
			Spacer(Modifier.width(8.dp))
			Text(msg.author, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
			if (msg.fromDiscord) {
				Spacer(Modifier.width(6.dp))
				Box(
					modifier = Modifier
						.clip(RoundedCornerShape(6.dp))
						.background(DDiscord)
						.padding(horizontal = 5.dp, vertical = 1.dp),
				) {
					Text("Discord", color = Color.White, fontSize = 9.sp, fontWeight = FontWeight.Bold)
				}
			}
			Spacer(Modifier.weight(1f))
			Text(msg.timestamp, color = DMuted, fontSize = 10.sp)
		}
		Text(msg.body, color = Color(0xFFEAE4F5), fontSize = 13.sp, lineHeight = 18.sp)
		Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
			Text(
				text = "Reply",
				color = DLavender,
				fontSize = 11.sp,
				fontWeight = FontWeight.SemiBold,
				modifier = Modifier.clickable(onClick = onReply),
			)
			if (onOpenUrl != null) {
				Text(
					text = "Open on GitHub →",
					color = DSakura,
					fontSize = 11.sp,
					fontWeight = FontWeight.SemiBold,
					modifier = Modifier.clickable(onClick = onOpenUrl),
				)
			}
		}
	}
}

private fun fetchGitHubDiscussionFeed(): List<DiscussionMessage> = runCatching {
	val client = OkHttpClient()
	val req = Request.Builder()
		.url("https://api.github.com/repos/YoMitsuApp/yomitsu-discussion/issues?state=open&per_page=10")
		.header("Accept", "application/vnd.github+json")
		.header("User-Agent", "YoMiTsu/5.0.0")
		.build()
	client.newCall(req).execute().use { resp ->
		if (!resp.isSuccessful) return emptyList()
		val body = resp.body?.string().orEmpty()
		val arr = Json.parseToJsonElement(body).jsonArray
		val avatars = listOf(
			R.drawable.ic_neko_digital_neko,
			R.drawable.ic_neko_midnight_reader,
			R.drawable.ic_neko_shrine_neko,
			R.drawable.ic_neko_gamer_neko,
		)
		arr.mapIndexed { idx, el ->
			val obj = el.jsonObject
			val user = obj["user"]?.jsonObject?.get("login")?.jsonPrimitive?.content ?: "YoMiTsu"
			val title = obj["title"]?.jsonPrimitive?.content.orEmpty()
			val text = obj["body"]?.jsonPrimitive?.content.orEmpty().take(280)
			val htmlUrl = obj["html_url"]?.jsonPrimitive?.content
			val created = obj["created_at"]?.jsonPrimitive?.content?.take(10).orEmpty()
			DiscussionMessage(
				id = "gh_${obj["id"]?.jsonPrimitive?.content ?: idx}",
				author = user,
				body = if (text.isNotBlank()) "$title\n$text" else title,
				timestamp = created,
				avatarRes = avatars[idx % avatars.size],
				url = htmlUrl,
			)
		}
	}
}.getOrDefault(emptyList())
