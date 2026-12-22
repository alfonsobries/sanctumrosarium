package app.sanctamaria.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.content.Auxilium
import app.sanctamaria.core.content.ContentSource
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.design.ArtworkFrame
import app.sanctamaria.design.ArtworkThumbnail
import app.sanctamaria.design.Card
import app.sanctamaria.design.Chevron
import app.sanctamaria.design.Divider
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LinkCard
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Reading
import app.sanctamaria.design.Screen
import app.sanctamaria.design.Segments
import app.sanctamaria.design.SourceLink
import app.sanctamaria.design.isWide

private val prayers = listOf(
    PrayerId.SIGN_OF_THE_CROSS,
    PrayerId.APOSTLES_CREED,
    PrayerId.OUR_FATHER,
    PrayerId.HAIL_MARY,
    PrayerId.GLORY_BE,
    PrayerId.FATIMA_PRAYER,
    PrayerId.HAIL_HOLY_QUEEN,
    PrayerId.CLOSING_PRAYER,
    PrayerId.LITANY_OF_LORETO,
)

@Composable
fun LearnTab(navigator: Navigator) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val book = model.book(model.readingLocale(LocalContext.current))
    Screen(stringResource(R.string.learn_title)) { padding ->
        Reading(padding, if (isWide()) 1000.dp else 680.dp) {
            Columns(
                {
                    LinkCard(
                        R.drawable.ic_rosary,
                        stringResource(R.string.learn_start),
                        stringResource(R.string.learn_start_detail),
                    ) { navigator.open(Route.Lesson) }
                },
                {
                    LinkCard(
                        R.drawable.ic_auto_stories,
                        stringResource(R.string.learn_promises),
                        stringResource(R.string.learn_promises_detail),
                    ) { navigator.open(Route.Promises) }
                },
            )
            Eyebrow(stringResource(R.string.learn_mysteries))
            val sets: List<@Composable () -> Unit> = MysterySet.entries.map { set ->
                {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Muted(copy.set(set), Modifier.padding(horizontal = 4.dp))
                        MysteryList(set, navigator)
                    }
                }
            }
            Columns(*sets.toTypedArray())
            Eyebrow(stringResource(R.string.learn_prayers))
            Card {
                val known = prayers.mapNotNull { id -> book.prayer(id)?.let { id to it.title } }
                known.forEachIndexed { index, (id, title) ->
                    if (index > 0) {
                        Divider()
                    }
                    SettingRow(title, onClick = { navigator.open(Route.Prayer(id.id)) }) { Chevron() }
                }
            }
        }
    }
}

/** Side by side in pairs where there is room, one under another where there is not. */
@Composable
private fun Columns(vararg items: @Composable () -> Unit) {
    val across = if (isWide()) 2 else 1
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        items.toList().chunked(across).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                row.forEach { Box(Modifier.weight(1f)) { it() } }
            }
        }
    }
}

@Composable
private fun MysteryList(set: MysterySet, navigator: Navigator) {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val reading = model.readingLocale(LocalContext.current)
    Card {
        model.content.mysteries(set).forEachIndexed { index, mystery ->
            if (index > 0) {
                Divider()
            }
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable { navigator.open(Route.Mystery(mystery.id)) }
                    .heightIn(min = 56.dp)
                    .padding(16.dp, 10.dp),
                Arrangement.spacedBy(12.dp),
                Alignment.CenterVertically,
            ) {
                theme.artwork(mystery.id)?.let {
                    ArtworkThumbnail(it, Modifier.size(44.dp, 48.dp).clip(RoundedCornerShape(8.dp)))
                }
                Muted("${mystery.order}")
                Text(mystery.title(reading), Modifier.weight(1f), style = theme.type.callout)
                Chevron()
            }
        }
    }
}

@Composable
fun MysteryScreen(id: String, navigator: Navigator) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val reading = model.readingLocale(LocalContext.current)
    val mystery = model.content.mystery(id) ?: return
    var ref by rememberSaveable { mutableStateOf(mystery.readings.firstOrNull()?.ref) }
    Screen(copy.setShort(mystery.set), navigator::back) { padding ->
        Reading(padding) {
            val artwork = theme.artwork(id)
            artwork?.let {
                Box(Modifier.fillMaxWidth(), Alignment.Center) { ArtworkFrame(it, Modifier.widthIn(max = 560.dp)) }
            }
            Column {
                Eyebrow(copy.ordinal(mystery))
                Text(mystery.title(reading), Modifier.semantics { heading() }, style = theme.type.display)
                artwork?.let { Muted("${it.artist}, ${it.title}", style = theme.type.caption) }
            }
            if (mystery.readings.size > 1) {
                Segments(
                    mystery.readings,
                    mystery.readings.first { it.ref == ref },
                    { option ->
                        option.evangelist?.let(copy::evangelist)
                            ?: model.passage(option.ref, reading)?.displayRef ?: option.ref
                    },
                ) { ref = it.ref }
            }
            ref?.let { model.passage(it, reading) }?.let { passage ->
                Eyebrow(passage.displayRef, color = theme.rubric)
                SelectionContainer { Text(passage.text, style = theme.type.scripture(20)) }
            }
        }
    }
}

@Composable
fun PrayerScreen(id: PrayerId, navigator: Navigator) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val reading = model.readingLocale(LocalContext.current)
    val spanish = if (reading == PrayerLocale.SPAIN) PrayerLocale.SPAIN else PrayerLocale.MEXICO
    val available = listOf(spanish, PrayerLocale.ENGLISH, PrayerLocale.LATIN).filter { model.book(it).prayer(id) != null }
    var chosen: PrayerLocale? by rememberSaveable { mutableStateOf(null) }
    val locale = chosen ?: reading.takeIf { it in available } ?: available.first()
    Screen(model.book(reading).prayer(id)?.title.orEmpty(), navigator::back) { padding ->
        Reading(padding) {
            if (available.size > 1) {
                Segments(available, locale, copy::ownName) { chosen = it }
            }
            val book = model.book(locale)
            val prayer = book.prayer(id) ?: return@Reading
            Text(prayer.title, Modifier.semantics { heading() }, style = theme.type.title)
            SelectionContainer {
                if (id == PrayerId.LITANY_OF_LORETO) {
                    val items = book.litany.map { Auxilium.Item(it.call, it.response) }
                    Litany(items, theme.type.scripture(19), theme.type.scripture(19, italic = true))
                } else {
                    PrayerLines(prayer, TextSize.REGULAR)
                }
            }
            if (prayer.responseFrom != null) {
                Text(
                    stringResource(R.string.guide_response),
                    color = theme.rubric,
                    style = theme.type.scripture(15, italic = true),
                )
            }
            Source(prayer.source, "${stringResource(R.string.learn_source)}: ")
        }
    }
}

@Composable
fun Source(source: ContentSource, prefix: String = "") =
    SourceLink("$prefix${source.publisher}, ${source.title}", source.url)

@Composable
fun PromisesScreen(navigator: Navigator) {
    val theme = LocalTheme.current
    val promises = LocalModel.current.learn(LocalContext.current).promises
    Screen(stringResource(R.string.learn_promises), navigator::back) { padding ->
        Reading(padding, spacing = 28.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    stringResource(R.string.learn_pious_tradition),
                    Modifier.border(1.dp, theme.rubric, CircleShape).padding(12.dp, 4.dp),
                    color = theme.rubric,
                    style = theme.type.caption,
                )
                Text(promises.intro, style = theme.type.body)
            }
            Card {
                Column(Modifier.padding(20.dp), Arrangement.spacedBy(20.dp)) {
                    promises.promises.forEach { promise ->
                        Row(
                            Modifier.semantics(mergeDescendants = true) {},
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Text(
                                "${promise.n}",
                                Modifier.width(24.dp).alignByBaseline(),
                                color = theme.accent,
                                style = theme.type.footnote,
                                fontWeight = FontWeight.SemiBold,
                                textAlign = TextAlign.End,
                                maxLines = 1,
                                softWrap = false,
                            )
                            Text(promise.text, Modifier.alignByBaseline(), style = theme.type.scripture(18))
                        }
                    }
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Eyebrow(stringResource(R.string.learn_how_to_read))
                promises.understanding.forEach { note ->
                    Column {
                        Text(note.text, style = theme.type.callout)
                        note.sources.forEach { Source(it) }
                    }
                }
            }
            Column {
                Eyebrow(stringResource(R.string.learn_sources))
                promises.sources.forEach { Source(it) }
            }
        }
    }
}
