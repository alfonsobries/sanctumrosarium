package app.sanctamaria.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.data.JournalEntry
import app.sanctamaria.core.data.JournalTotals
import app.sanctamaria.design.Card
import app.sanctamaria.design.Divider
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Reading
import app.sanctamaria.design.Screen
import app.sanctamaria.design.Symbol
import app.sanctamaria.design.isWide
import java.time.LocalDate
import java.time.YearMonth

@Composable
fun JournalTab() {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val today = model.today
    var month: YearMonth by rememberSaveable { mutableStateOf(YearMonth.from(today)) }
    var selected: LocalDate by rememberSaveable { mutableStateOf(today) }
    var entries: List<JournalEntry> by remember { mutableStateOf(emptyList()) }
    var totals by remember { mutableStateOf(JournalTotals()) }
    var removing: JournalEntry? by remember { mutableStateOf(null) }
    LaunchedEffect(month, model.journalRevision) {
        entries = model.entries(month.atDay(1), month.atEndOfMonth())
        totals = model.totals()
    }

    Screen(stringResource(R.string.journal_title)) { padding ->
        Reading(padding, if (isWide()) 1000.dp else 680.dp) {
            if (model.isJournalUnavailable) {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Symbol(R.drawable.ic_warning, tint = theme.rubric)
                    Text(
                        stringResource(R.string.journal_unavailable),
                        color = theme.rubric,
                        style = theme.type.callout,
                    )
                }
            }
            val calendar = @Composable { Month(month, selected, entries, { month = it }, { selected = it }) }
            val day = @Composable {
                if (!model.isJournalUnavailable) {
                    Day(selected, entries.filter { it.prayedOn == selected }) { removing = it }
                }
            }
            // Any narrower, the days of the month would be hard to touch.
            if (isWide(from = 840.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(32.dp)) {
                    Box(Modifier.weight(1.1f)) { calendar() }
                    Box(Modifier.weight(1f)) { day() }
                }
            } else {
                calendar()
                day()
            }
            if (totals.days > 0) {
                Totals(totals)
            }
        }
    }
    removing?.let { entry ->
        AlertDialog(
            onDismissRequest = { removing = null },
            title = { Text(stringResource(R.string.journal_delete_title)) },
            confirmButton = {
                TextButton({
                    model.remove(entry)
                    removing = null
                }) { Text(stringResource(R.string.journal_delete), color = theme.rubric) }
            },
            dismissButton = { TextButton({ removing = null }) { Text(stringResource(R.string.journal_cancel)) } },
        )
    }
}

@Composable
private fun Month(
    month: YearMonth,
    selected: LocalDate,
    entries: List<JournalEntry>,
    onMonth: (YearMonth) -> Unit,
    onSelect: (LocalDate) -> Unit,
) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val today = model.today
    val decades = remember(entries) { entries.groupBy { it.prayedOn }.mapValues { (_, day) -> day.sumOf { it.decades } } }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                copy.month(month.atDay(1)),
                Modifier.weight(1f).semantics { heading() },
                style = theme.type.headline,
            )
            IconButton({ onMonth(month.minusMonths(1)) }) {
                Symbol(R.drawable.ic_chevron_left, copy.month(month.minusMonths(1).atDay(1)))
            }
            IconButton({ onMonth(month.plusMonths(1)) }, enabled = month < YearMonth.from(today)) {
                Symbol(R.drawable.ic_chevron_right, copy.month(month.plusMonths(1).atDay(1)))
            }
        }
        val first = month.atDay(1)
        val monday = first.minusDays(first.dayOfWeek.value - 1L)
        Row(Modifier.clearAndSetSemantics {}) {
            for (offset in 0L..6L) {
                Muted(
                    copy.weekdayInitial(monday.plusDays(offset)),
                    Modifier.weight(1f),
                    theme.type.caption,
                    TextAlign.Center,
                )
            }
        }
        generateSequence(monday) { it.plusWeeks(1) }.takeWhile { it <= month.atEndOfMonth() }.forEach { week ->
            Row {
                for (offset in 0L..6L) {
                    val date = week.plusDays(offset)
                    Box(Modifier.weight(1f), Alignment.Center) {
                        if (YearMonth.from(date) == month) {
                            Day(date, decades[date], date == selected, date == today) { onSelect(date) }
                        }
                    }
                }
            }
        }
        if (model.isJournalUnavailable) {
            return@Column
        }
        val isEmpty = decades.isEmpty() && month == YearMonth.from(today)
        Muted(
            if (isEmpty) {
                stringResource(R.string.journal_empty)
            } else {
                pluralStringResource(R.plurals.journal_month_days, decades.size, decades.size)
            },
            Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun Day(date: LocalDate, decades: Int?, isSelected: Boolean, isToday: Boolean, onSelect: () -> Unit) {
    val theme = LocalTheme.current
    val label = LocalCopy.current.day(date)
    val state = decades?.let { pluralStringResource(R.plurals.journal_decades, it, it) }.orEmpty()
    Column(
        Modifier
            .size(48.dp)
            .clip(CircleShape)
            .background(if (isSelected) theme.surfaceRaised else Color.Transparent)
            .border(1.dp, if (isToday) theme.accent else Color.Transparent, CircleShape)
            .clickable(onClick = onSelect)
            .clearAndSetSemantics {
                contentDescription = label
                stateDescription = state
                selected = isSelected
                onClick {
                    onSelect()
                    true
                }
            },
        Arrangement.Center,
        Alignment.CenterHorizontally,
    ) {
        Text(
            "${date.dayOfMonth}",
            color = if (decades == null) theme.muted else theme.foreground,
            style = theme.type.callout,
            maxLines = 1,
        )
        Box(Modifier.size(6.dp).clip(CircleShape).background(if (decades == null) Color.Transparent else theme.accent))
    }
}

@Composable
private fun Day(date: LocalDate, entries: List<JournalEntry>, onRemove: (JournalEntry) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(LocalCopy.current.day(date))
        if (entries.isEmpty()) {
            Muted(stringResource(R.string.journal_nothing))
        } else {
            Card {
                entries.forEachIndexed { index, entry ->
                    if (index > 0) {
                        Divider()
                    }
                    Entry(entry) { onRemove(entry) }
                }
            }
        }
    }
}

@Composable
private fun Entry(entry: JournalEntry, onRemove: () -> Unit) {
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    var isOpen by remember { mutableStateOf(false) }
    val isWhole = entry.decades == 5
    Row(
        Modifier.fillMaxWidth().padding(16.dp, 8.dp, 4.dp, 8.dp),
        Arrangement.spacedBy(12.dp),
        Alignment.CenterVertically,
    ) {
        Symbol(if (isWhole) R.drawable.ic_rosary else R.drawable.ic_decade, tint = theme.accent)
        Column(Modifier.weight(1f)) {
            Text(
                if (isWhole) {
                    stringResource(R.string.journal_entry_rosary)
                } else {
                    pluralStringResource(R.plurals.journal_entry_decades, entry.decades, entry.decades)
                },
                style = theme.type.callout,
            )
            Muted("${copy.set(entry.mysterySet)} · ${copy.locale(entry.locale)}")
        }
        val minutes = ((entry.durationSeconds + 30) / 60).coerceAtLeast(1)
        Muted(pluralStringResource(R.plurals.home_minutes, minutes, minutes))
        Box {
            IconButton({ isOpen = true }) {
                Symbol(R.drawable.ic_more_vert, stringResource(R.string.journal_delete), tint = theme.muted)
            }
            DropdownMenu(isOpen, { isOpen = false }, containerColor = theme.surfaceRaised) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.journal_delete), color = theme.rubric) },
                    leadingIcon = { Symbol(R.drawable.ic_delete, tint = theme.rubric) },
                    onClick = {
                        isOpen = false
                        onRemove()
                    },
                )
            }
        }
    }
}

@Composable
private fun Totals(totals: JournalTotals) {
    val theme = LocalTheme.current
    val texts = listOf(
        pluralStringResource(R.plurals.journal_rosaries, totals.rosaries, totals.rosaries),
        pluralStringResource(R.plurals.journal_decades, totals.decades, totals.decades),
        pluralStringResource(R.plurals.journal_days, totals.days, totals.days),
    )
    Row(Modifier.height(IntrinsicSize.Min), Arrangement.spacedBy(12.dp)) {
        texts.forEach { text ->
            Card(Modifier.weight(1f).fillMaxHeight()) {
                Box(Modifier.fillMaxSize().heightIn(min = 48.dp).padding(8.dp), Alignment.Center) {
                    Text(text, style = theme.type.footnote, textAlign = TextAlign.Center)
                }
            }
        }
    }
}
