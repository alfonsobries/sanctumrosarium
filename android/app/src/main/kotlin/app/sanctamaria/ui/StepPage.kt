package app.sanctamaria.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.audio.Player
import app.sanctamaria.core.content.Auxilium
import app.sanctamaria.core.content.Prayer
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.Step
import app.sanctamaria.core.engine.guideNoteAt
import app.sanctamaria.design.ArtworkFrame
import app.sanctamaria.design.ArtworkThumbnail
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Symbol
import app.sanctamaria.model.PrayerModel

/** One leaf of the prayer: which mystery, a note for those learning, and the words. */
@Composable
fun StepPage(prayer: PrayerModel, index: Int, bottom: Dp, modifier: Modifier = Modifier) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val step = prayer.steps[index]
    BoxWithConstraints(modifier.fillMaxSize(), Alignment.TopCenter) {
        val room = maxHeight - bottom
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = if (step.isAnnouncement) 920.dp else 680.dp)
                    .fillMaxWidth()
                    .padding(24.dp, 12.dp, 24.dp, bottom)
                    .heightIn(min = if (step.isAnnouncement) maxOf(0.dp, room - 24.dp) else 0.dp),
                if (step.isAnnouncement) {
                    Arrangement.spacedBy(16.dp, Alignment.CenterVertically)
                } else {
                    Arrangement.spacedBy(16.dp)
                },
            ) {
                val mystery = prayer.mysteryId(step)?.let(model.content::mystery)
                if (!step.isAnnouncement && mystery != null) {
                    Row(
                        Modifier.padding(bottom = 8.dp),
                        Arrangement.spacedBy(12.dp),
                        Alignment.CenterVertically,
                    ) {
                        theme.artwork(mystery.id)?.let { ArtworkThumbnail(it, Modifier.size(40.dp).clip(CircleShape)) }
                        Text(copy.ordinal(mystery).uppercase(), color = theme.accent, style = theme.type.eyebrow)
                    }
                }
                if (model.settings.guided) {
                    prayer.steps.guideNoteAt(index)?.let {
                        Text(copy.guide(it), color = theme.rubric, style = theme.type.scripture(16, italic = true))
                    }
                }
                val isInterrupted = model.player.status == Player.Status.INTERRUPTED
                if (index == prayer.position && prayer.isListening && isInterrupted) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Symbol(R.drawable.ic_pause_circle, size = 20.dp, tint = theme.accent)
                        Text(
                            stringResource(R.string.pray_interrupted),
                            color = theme.accent,
                            style = theme.type.footnote,
                        )
                    }
                }
                if (step.prayer != null) {
                    Eyebrow(copy.heading(step))
                }
                Words(prayer, step, room)
            }
        }
    }
}

@Composable
private fun Words(prayer: PrayerModel, step: Step, room: Dp) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val size = model.settings.textSize
    val locale = prayer.plan.locale
    when (val kind = step.kind) {
        is Step.Kind.Announce -> Announcement(kind.mysteryId, prayer, room)
        is Step.Kind.Read -> {
            val passage = model.passage(kind.reading.ref, locale)
            val ref = passage?.displayRef ?: kind.reading.ref
            val from = kind.reading.evangelist?.let {
                "${stringResource(R.string.pray_reading_from, copy.evangelist(it))} · $ref"
            }
            Eyebrow(from ?: ref, color = theme.rubric)
            Text(passage?.text ?: kind.reading.book, style = theme.type.prayer(size, -2))
        }
        is Step.Kind.Prayer ->
            if (kind.prayer == PrayerId.LITANY_OF_LORETO) {
                Litany(
                    prayer.book.litany.map { Auxilium.Item(it.call, it.response) },
                    theme.type.prayer(size, -3),
                    theme.type.prayer(size, -3, italic = true),
                )
            } else {
                prayer.book.prayer(kind.prayer)?.let { PrayerLines(it, size) }
            }
    }
}

@Composable
private fun Announcement(id: String, prayer: PrayerModel, room: Dp) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val mystery = model.content.mystery(id) ?: return
    val artwork = theme.artwork(id)
    val names = @Composable {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                copy.ordinal(mystery).uppercase(),
                color = theme.accent,
                style = theme.type.eyebrow,
                textAlign = TextAlign.Center,
            )
            Text(
                mystery.title(prayer.plan.locale),
                Modifier.semantics { heading() },
                style = theme.type.prayer(model.settings.textSize, 4),
                textAlign = TextAlign.Center,
            )
        }
    }
    BoxWithConstraints(Modifier.fillMaxWidth(), Alignment.Center) {
        // Lying down there is no height for both, one above the other.
        if (maxWidth > room) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(32.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                artwork?.let { ArtworkFrame(it, Modifier.widthIn(max = minOf(room * 0.9f, this@BoxWithConstraints.maxWidth / 2))) }
                Box(Modifier.weight(1f, fill = false)) { names() }
            }
        } else {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                artwork?.let { ArtworkFrame(it, Modifier.widthIn(max = minOf(560.dp, maxOf(160.dp, room * 0.62f)))) }
                names()
            }
        }
    }
}

/** A prayer line by line; the part the others answer is set apart in italics. */
@Composable
fun PrayerLines(prayer: Prayer, size: TextSize) {
    val theme = LocalTheme.current
    val split = prayer.responseFrom ?: prayer.lines.size
    val style = theme.type.prayer(size)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        prayer.lines.forEachIndexed { index, line ->
            when {
                index >= split -> Text(line, color = theme.muted, style = theme.type.prayer(size, italic = true))
                index == 0 && theme.skin.dropCap -> Text(
                    buildAnnotatedString {
                        withStyle(
                            SpanStyle(theme.rubric, style.fontSize * 1.6f, fontFamily = theme.type.displayFamily),
                        ) { append(line.take(1)) }
                        append(line.drop(1))
                    },
                    style = style,
                )
                else -> Text(line, style = style)
            }
        }
    }
}

@Composable
fun Litany(items: List<Auxilium.Item>, call: TextStyle, response: TextStyle) {
    val theme = LocalTheme.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items.forEach { item ->
            Column(Modifier.semantics(mergeDescendants = true) {}) {
                Text(item.call, style = call)
                item.response?.let { Text(it, color = theme.muted, style = response) }
            }
        }
    }
}
