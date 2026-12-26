package io.github.yomitsuapp.yomitsu.core.startup

import android.media.AudioManager
import android.media.ToneGenerator
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * Hardware-accelerated pure-Kotlin Compose Canvas startup choreography overlay for all 12
 * YoMiTsu "Midnight Neko" launch animations. Runs non-blocking over MainActivity while the Hub loads.
 */
@Composable
fun StartupAnimationOverlay(
	animation: StartupAnimationEntry,
	config: StartupAnimationConfig,
	onFinished: () -> Unit,
) {
	val progress = remember(animation.id) { Animatable(0f) }
	val exitAlpha = remember(animation.id) { Animatable(1f) }
	val accent = remember(animation.accentHex) { Color(animation.accentHex) }
	val secondary = remember(animation.secondaryHex) { Color(animation.secondaryHex) }
	val effectiveDuration = remember(animation.baseDurationMs, config.speedMultiplier, config.reduceMotion) {
		val scaled = (animation.baseDurationMs / config.speedMultiplier.coerceIn(0.5f, 2.0f)).toInt()
		if (config.reduceMotion) scaled.coerceAtMost(350) else scaled.coerceIn(400, 2600)
	}

	LaunchedEffect(animation.id, effectiveDuration) {
		if (config.playChime) {
			runCatching {
				val tg = ToneGenerator(AudioManager.STREAM_MUSIC, 22)
				tg.startTone(ToneGenerator.TONE_PROP_BEEP, 90)
				delay(120)
				tg.release()
			}
		}
		progress.animateTo(
			targetValue = 1f,
			animationSpec = tween(durationMillis = effectiveDuration, easing = FastOutSlowInEasing),
		)
		delay(if (config.reduceMotion) 120L else 220L)
		exitAlpha.animateTo(0f, animationSpec = tween(durationMillis = 260, easing = LinearEasing))
		onFinished()
	}

	val p = progress.value
	val titleAlpha = ((p - 0.35f) / 0.45f).coerceIn(0f, 1f)
	val iconScale = when {
		config.reduceMotion -> 1f
		p < 0.55f -> 0.72f + (p / 0.55f) * 0.34f
		else -> 1.06f - ((p - 0.55f) / 0.45f) * 0.06f
	}

	Box(
		modifier = Modifier
			.fillMaxSize()
			.alpha(exitAlpha.value)
			.background(Color(0xFF0D0D12))
			.clickable(
				interactionSource = remember { MutableInteractionSource() },
				indication = null,
				onClick = onFinished,
			),
		contentAlignment = Alignment.Center,
	) {
		// Full-screen animated vector/particle stage
		Canvas(modifier = Modifier.fillMaxSize()) {
			val center = Offset(size.width / 2f, size.height * 0.45f)
			val baseRadius = size.minDimension * 0.38f

			// Optional radial purple glow backdrop
			if (config.showPurpleGlow) {
				val glowRadius = baseRadius * (1.2f + p * 0.9f)
				drawCircle(
					brush = Brush.radialGradient(
						colors = listOf(
							accent.copy(alpha = 0.28f * (0.4f + p * 0.6f)),
							secondary.copy(alpha = 0.10f * p),
							Color.Transparent,
						),
						center = center,
						radius = glowRadius,
					),
					radius = glowRadius,
					center = center,
				)
			}

			// Specific pure-Kotlin choreography per selected animation ID
			when (animation.id) {
				"digital_neko" -> drawDigitalNeko(center, baseRadius, p, accent, secondary)
				"midnight_reader" -> drawMidnightReader(center, baseRadius, p, accent, secondary)
				"pocket_neko" -> drawPocketNeko(center, baseRadius, p, accent, secondary)
				"tablet_companion" -> drawTabletCompanion(center, baseRadius, p, accent, secondary)
				"cinematic_neko" -> drawCinematicNeko(center, baseRadius, p, accent, secondary)
				"moonlight_dream" -> drawMoonlightDream(center, baseRadius, p, accent, secondary)
				"neon_neko" -> drawNeonNeko(center, baseRadius, p, accent, secondary)
				"sakura_night" -> drawSakuraNight(center, baseRadius, p, accent, secondary)
				"portal_neko" -> drawPortalNeko(center, baseRadius, p, accent, secondary)
				"story_universe" -> drawStoryUniverse(center, baseRadius, p, accent, secondary)
				"cozy_kotatsu" -> drawCozyKotatsu(center, baseRadius, p, accent, secondary)
				"purple_paw" -> drawPurplePaw(center, baseRadius, p, accent, secondary)
				else -> drawDigitalNeko(center, baseRadius, p, accent, secondary)
			}

			// Optional ambient sakura/star particles
			if (config.showParticles && !config.reduceMotion) {
				drawAmbientParticles(p, accent, secondary, sakura = animation.id == "sakura_night" || animation.id == "moonlight_dream")
			}
		}

		// Centered mascot emblem + wordmark/tagline fade-in
		Column(
			horizontalAlignment = Alignment.CenterHorizontally,
			verticalArrangement = Arrangement.Center,
		) {
			Box(
				modifier = Modifier
					.size(116.dp)
					.scale(iconScale)
					.alpha((p * 1.8f).coerceIn(0f, 1f))
					.clip(RoundedCornerShape(28.dp)),
				contentAlignment = Alignment.Center,
			) {
				Image(
					painter = painterResource(animation.previewIconRes),
					contentDescription = animation.title,
					modifier = Modifier.fillMaxSize(),
				)
			}
			if (config.showTitleTagline) {
				Spacer(Modifier.height(22.dp))
				Text(
					text = "YoMiTsu",
					color = Color.White,
					fontSize = 34.sp,
					fontWeight = FontWeight.ExtraBold,
					letterSpacing = 1.5.sp,
					modifier = Modifier.alpha(titleAlpha),
				)
				Spacer(Modifier.height(6.dp))
				Text(
					text = "Track • Read • Watch • Enjoy",
					color = Color(0xFFC4A7E7),
					fontSize = 13.sp,
					fontWeight = FontWeight.Medium,
					letterSpacing = 1.2.sp,
					modifier = Modifier.alpha(titleAlpha * 0.92f),
				)
			}
		}
	}
}

private fun DrawScope.drawDigitalNeko(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Opening purple laptop lid beam beneath the mascot
	val lidOpen = (p / 0.6f).coerceIn(0f, 1f)
	val w = r * 1.15f
	val h = r * 0.62f * lidOpen
	drawRoundRect(
		brush = Brush.verticalGradient(listOf(accent.copy(alpha = 0.35f * lidOpen), Color.Transparent)),
		topLeft = Offset(center.x - w / 2f, center.y - h / 2f - r * 0.1f),
		size = Size(w, h + r * 0.3f),
		cornerRadius = CornerRadius(24f, 24f),
	)
	drawCircle(
		color = secondary.copy(alpha = 0.45f * (1f - p * 0.4f)),
		radius = r * (0.65f + lidOpen * 0.4f),
		center = center,
		style = Stroke(width = 3f),
	)
}

private fun DrawScope.drawMidnightReader(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Two outward fluttering book pages opening symmetrically
	val spread = (p * 1.15f).coerceIn(0f, 1f)
	for (i in 0..2) {
		val angle = (22f + i * 16f) * spread
		rotate(-angle, pivot = Offset(center.x, center.y + r * 0.15f)) {
			drawRoundRect(
				color = accent.copy(alpha = (0.28f - i * 0.06f) * spread),
				topLeft = Offset(center.x - r * 0.85f, center.y - r * 0.35f),
				size = Size(r * 0.85f, r * 0.6f),
				cornerRadius = CornerRadius(12f, 12f),
			)
		}
		rotate(angle, pivot = Offset(center.x, center.y + r * 0.15f)) {
			drawRoundRect(
				color = secondary.copy(alpha = (0.26f - i * 0.06f) * spread),
				topLeft = Offset(center.x, center.y - r * 0.35f),
				size = Size(r * 0.85f, r * 0.6f),
				cornerRadius = CornerRadius(12f, 12f),
			)
		}
	}
}

private fun DrawScope.drawPocketNeko(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Expanding phone tap ripples
	for (i in 0..2) {
		val wave = ((p * 1.4f) - i * 0.28f).coerceIn(0f, 1f)
		if (wave > 0f) {
			drawCircle(
				color = if (i % 2 == 0) accent.copy(alpha = (1f - wave) * 0.6f) else secondary.copy(alpha = (1f - wave) * 0.45f),
				radius = r * (0.35f + wave * 1.25f),
				center = center,
				style = Stroke(width = (1f - wave) * 6f + 1f),
			)
		}
	}
}

private fun DrawScope.drawTabletCompanion(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Horizontal swipe shimmer bar across a tablet frame
	val frameW = r * 1.3f
	val frameH = r * 0.92f
	val left = center.x - frameW / 2f
	val top = center.y - frameH / 2f
	drawRoundRect(
		color = accent.copy(alpha = 0.35f * p),
		topLeft = Offset(left, top),
		size = Size(frameW, frameH),
		cornerRadius = CornerRadius(32f, 32f),
		style = Stroke(width = 4f),
	)
	val swipeX = left + frameW * p
	drawLine(
		color = secondary.copy(alpha = 0.7f * sin(p * PI).toFloat()),
		start = Offset(swipeX, top + 16f),
		end = Offset(swipeX, top + frameH - 16f),
		strokeWidth = 8f,
		cap = StrokeCap.Round,
	)
}

private fun DrawScope.drawCinematicNeko(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// CRT power-on horizontal line expanding vertically into TV frame
	val expand = ((p - 0.15f) / 0.55f).coerceIn(0f, 1f)
	val tvW = r * (0.25f + p.coerceAtMost(0.4f) * 2.5f)
	val tvH = r * (0.04f + expand * 0.95f)
	drawRoundRect(
		color = accent.copy(alpha = 0.30f),
		topLeft = Offset(center.x - tvW / 2f, center.y - tvH / 2f),
		size = Size(tvW, tvH),
		cornerRadius = CornerRadius(28f, 28f),
		style = Stroke(width = 4f),
	)
	// Pulsing play triangle ring
	drawCircle(
		color = secondary.copy(alpha = sin(p * PI).toFloat() * 0.55f),
		radius = r * (0.52f + expand * 0.38f),
		center = center,
		style = Stroke(width = 3f),
	)
}

private fun DrawScope.drawMoonlightDream(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Glowing crescent moon arc
	drawArc(
		color = secondary.copy(alpha = 0.55f * p),
		startAngle = 110f,
		sweepAngle = 220f * p,
		useCenter = false,
		topLeft = Offset(center.x - r * 0.95f, center.y - r * 0.95f),
		size = Size(r * 1.9f, r * 1.9f),
		style = Stroke(width = 10f, cap = StrokeCap.Round),
	)
	drawCircle(
		color = accent.copy(alpha = 0.28f * p),
		radius = r * 1.1f,
		center = center,
		style = Stroke(width = 2f),
	)
}

private fun DrawScope.drawNeonNeko(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Minimal glowing cat-ear contour traced fast
	val s = r * 0.85f
	val ears = Path().apply {
		moveTo(center.x - s, center.y + s * 0.4f)
		lineTo(center.x - s * 0.72f, center.y - s * 0.78f)
		lineTo(center.x - s * 0.22f, center.y - s * 0.32f)
		lineTo(center.x + s * 0.22f, center.y - s * 0.32f)
		lineTo(center.x + s * 0.72f, center.y - s * 0.78f)
		lineTo(center.x + s, center.y + s * 0.4f)
	}
	drawPath(
		path = ears,
		brush = Brush.horizontalGradient(listOf(accent, secondary)),
		alpha = (p * 1.4f).coerceIn(0f, 1f),
		style = Stroke(width = 5f, cap = StrokeCap.Round),
	)
}

private fun DrawScope.drawSakuraNight(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Drifting sakura petals
	for (i in 0..11) {
		val x = (size.width * ((i * 0.085f + p * 0.25f) % 1f))
		val y = size.height * ((i * 0.13f + p * 0.75f) % 1f)
		val pr = 6f + (i % 3) * 4f
		drawOval(
			color = if (i % 2 == 0) accent.copy(alpha = 0.65f * p) else secondary.copy(alpha = 0.45f * p),
			topLeft = Offset(x, y),
			size = Size(pr * 1.5f, pr),
		)
	}
	drawCircle(
		color = accent.copy(alpha = 0.25f * p),
		radius = r * (0.6f + p * 0.5f),
		center = center,
		style = Stroke(width = 3f),
	)
}

private fun DrawScope.drawPortalNeko(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Swirling concentric portal arcs
	for (i in 0..3) {
		val rad = r * (0.45f + i * 0.24f) * (0.5f + p * 0.5f)
		val start = p * (220f + i * 95f) * if (i % 2 == 0) 1f else -1f
		drawArc(
			color = if (i % 2 == 0) accent.copy(alpha = 0.55f - i * 0.1f) else secondary.copy(alpha = 0.45f - i * 0.08f),
			startAngle = start,
			sweepAngle = 210f,
			useCenter = false,
			topLeft = Offset(center.x - rad, center.y - rad),
			size = Size(rad * 2f, rad * 2f),
			style = Stroke(width = (6 - i).toFloat(), cap = StrokeCap.Round),
		)
	}
}

private fun DrawScope.drawStoryUniverse(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Orbiting stars/glyphs along two elliptical rings
	for (i in 0..7) {
		val ang = (i * 45f + p * 180f) * (PI / 180.0)
		val rx = r * (if (i % 2 == 0) 1.05f else 0.78f)
		val ry = r * (if (i % 2 == 0) 0.58f else 0.92f)
		val px = center.x + (cos(ang) * rx).toFloat()
		val py = center.y + (sin(ang) * ry).toFloat()
		drawCircle(
			color = if (i % 2 == 0) accent.copy(alpha = 0.75f * p) else secondary.copy(alpha = 0.65f * p),
			radius = if (i % 2 == 0) 7f else 5f,
			center = Offset(px, py),
		)
	}
	drawCircle(
		color = accent.copy(alpha = 0.28f * p),
		radius = r * 0.92f,
		center = center,
		style = Stroke(width = 2.5f),
	)
}

private fun DrawScope.drawCozyKotatsu(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Warm amber lantern aura merging into purple blanket glow
	val lanternCenter = Offset(center.x + r * 0.62f, center.y - r * 0.52f)
	drawCircle(
		brush = Brush.radialGradient(
			colors = listOf(accent.copy(alpha = 0.45f * p), Color.Transparent),
			center = lanternCenter,
			radius = r * 0.95f,
		),
		radius = r * 0.95f,
		center = lanternCenter,
	)
	drawCircle(
		color = secondary.copy(alpha = 0.28f * p),
		radius = r * (0.72f + p * 0.35f),
		center = center,
		style = Stroke(width = 4f),
	)
}

private fun DrawScope.drawPurplePaw(center: Offset, r: Float, p: Float, accent: Color, secondary: Color) {
	// Neon paw prints stepping diagonally toward center
	val steps = 4
	for (i in 0 until steps) {
		val thresh = i * 0.2f
		val alpha = ((p - thresh) / 0.25f).coerceIn(0f, 1f)
		if (alpha <= 0f) continue
		val fx = size.width * (0.22f + i * 0.19f)
		val fy = size.height * (0.74f - i * 0.16f)
		val pawColor = if (i % 2 == 0) accent.copy(alpha = alpha * 0.65f) else secondary.copy(alpha = alpha * 0.6f)
		drawCircle(pawColor, radius = 14f, center = Offset(fx, fy))
		drawCircle(pawColor, radius = 6f, center = Offset(fx - 14f, fy - 14f))
		drawCircle(pawColor, radius = 6f, center = Offset(fx, fy - 20f))
		drawCircle(pawColor, radius = 6f, center = Offset(fx + 14f, fy - 14f))
	}
}

private fun DrawScope.drawAmbientParticles(p: Float, accent: Color, secondary: Color, sakura: Boolean) {
	for (i in 0..16) {
		val seed = i * 37.3f
		val x = ((seed * 19f) % size.width)
		val y = ((seed * 41f) % size.height) - p * 70f * (if (i % 2 == 0) 1f else -1f)
		val rad = if (sakura) (3f + (i % 4) * 2f) else (2f + (i % 3) * 1.5f)
		val color = if (i % 3 == 0) Color(0xFFF472B6) else if (i % 2 == 0) secondary else accent
		drawCircle(
			color = color.copy(alpha = (0.25f + (i % 4) * 0.1f) * sin(p * PI).toFloat()),
			radius = rad,
			center = Offset(x, y.coerceIn(0f, size.height)),
		)
	}
}
