package io.github.yomitsuapp.yomitsu.core.ui.widgets

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.util.AttributeSet
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.graphics.ColorUtils
import io.github.yomitsuapp.parsers.model.MediaDomain
import io.github.yomitsuapp.yomitsu.core.model.displayLabel

/**
 * Sleek card-like 5-panel switcher (`Comics`, `Novels`, `Anime`, `Donghua`, `Dramas`)
 * placed at the top of Explore, Library, and History to keep every media domain cleanly organized.
 */
class MediaPanelSwitcherView @JvmOverloads constructor(
	context: Context,
	attrs: AttributeSet? = null,
	defStyleAttr: Int = 0,
) : HorizontalScrollView(context, attrs, defStyleAttr) {

	private val container = LinearLayout(context).apply {
		orientation = LinearLayout.HORIZONTAL
		gravity = Gravity.CENTER_VERTICAL
		val hPad = dp(12)
		val vPad = dp(6)
		setPadding(hPad, vPad, hPad, vPad)
	}

	private val cards = LinkedHashMap<MediaDomain, TextView>()
	private var selected: MediaDomain = MediaDomain.COMIC
	var onDomainSelected: ((MediaDomain) -> Unit)? = null

	init {
		isHorizontalScrollBarEnabled = false
		overScrollMode = OVER_SCROLL_NEVER
		clipToPadding = false
		addView(container, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))
		MediaDomain.entries.forEachIndexed { index, domain ->
			val pill = createCard(domain, index > 0)
			cards[domain] = pill
			container.addView(pill)
		}
		renderSelection()
	}

	fun setSelectedDomain(domain: MediaDomain) {
		if (selected == domain) return
		selected = domain
		renderSelection()
	}

	private fun createCard(domain: MediaDomain, addStartMargin: Boolean): TextView {
		val accent = accentFor(domain)
		return TextView(context).apply {
			text = "${glyphFor(domain)}  ${domain.displayLabel()}"
			textSize = 13f
			isSingleLine = true
			gravity = Gravity.CENTER
			includeFontPadding = false
			val h = dp(14)
			val v = dp(9)
			setPadding(h, v, h, v)
			isClickable = true
			isFocusable = true
			val lp = LinearLayout.LayoutParams(
				LinearLayout.LayoutParams.WRAP_CONTENT,
				LinearLayout.LayoutParams.WRAP_CONTENT,
			)
			if (addStartMargin) lp.marginStart = dp(8)
			layoutParams = lp
			setTextColor(ColorUtils.setAlphaComponent(accent, 235))
			setOnClickListener {
				performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
				if (selected != domain) {
					selected = domain
					renderSelection()
				}
				onDomainSelected?.invoke(domain)
			}
		}
	}

	private fun renderSelection() {
		cards.forEach { (domain, view) ->
			val accent = accentFor(domain)
			val isActive = domain == selected
			val bg = GradientDrawable().apply {
				shape = GradientDrawable.RECTANGLE
				cornerRadius = dp(14).toFloat()
				setColor(
					if (isActive) {
						ColorUtils.setAlphaComponent(accent, 48)
					} else {
						Color.parseColor("#CC141724")
					},
				)
				setStroke(
					if (isActive) dp(2) else dp(1),
					if (isActive) accent else ColorUtils.setAlphaComponent(accent, 72),
				)
			}
			view.background = bg
			view.elevation = if (isActive) dp(4).toFloat() else 0f
			view.setTextColor(
				ColorStateList.valueOf(
					if (isActive) Color.WHITE else Color.parseColor("#D8DCEB"),
				),
			)
			view.typeface = if (isActive) android.graphics.Typeface.DEFAULT_BOLD else android.graphics.Typeface.DEFAULT
		}
	}

	private fun accentFor(domain: MediaDomain): Int = when (domain) {
		MediaDomain.COMIC -> Color.parseColor("#38BDF8") // cyan
		MediaDomain.NOVEL -> Color.parseColor("#F59E0B") // warm amber
		MediaDomain.ANIME -> Color.parseColor("#A78BFA") // violet
		MediaDomain.DONGHUA -> Color.parseColor("#34D399") // jade emerald
		MediaDomain.DRAMA -> Color.parseColor("#FB7185") // rose
	}

	private fun glyphFor(domain: MediaDomain): String = when (domain) {
		MediaDomain.COMIC -> "✦"
		MediaDomain.NOVEL -> "◈"
		MediaDomain.ANIME -> "▶"
		MediaDomain.DONGHUA -> "❖"
		MediaDomain.DRAMA -> "◉"
	}

	private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
}
