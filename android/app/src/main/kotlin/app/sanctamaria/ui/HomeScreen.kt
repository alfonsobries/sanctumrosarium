package app.sanctamaria.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfoV2
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteDefaults
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffoldDefaults
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.content.Mystery
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.design.ArtworkFrame
import app.sanctamaria.design.Chevron
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LinkCard
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Reading
import app.sanctamaria.design.Screen
import app.sanctamaria.design.Symbol
import app.sanctamaria.design.isShort
import app.sanctamaria.design.isTextLarge
import app.sanctamaria.design.isWide
import java.time.LocalDate

enum class HomeTab(val id: String, @StringRes val label: Int, @DrawableRes val icon: Int) {
    PRAY("pray", R.string.tabs_pray, R.drawable.ic_rosary),
    LEARN("learn", R.string.tabs_learn, R.drawable.ic_menu_book),
    JOURNAL("journal", R.string.tabs_journal, R.drawable.ic_calendar_month),
}

@Composable
fun HomeScreen(
    navigator: Navigator,
    tab: HomeTab,
    onTab: (HomeTab) -> Unit,
    choosing: MysterySet?,
    onChoose: (MysterySet?) -> Unit,
) {
    val theme = LocalTheme.current
    val states = rememberSaveableStateHolder()
    BackHandler(tab != HomeTab.PRAY) { onTab(HomeTab.PRAY) }
    NavigationSuiteScaffold(
        navigationSuiteItems = {
            HomeTab.entries.forEach { item ->
                item(
                    selected = item == tab,
                    onClick = { onTab(item) },
                    icon = { Symbol(item.icon) },
                    label = { Text(stringResource(item.label)) },
                )
            }
        },
        layoutType = if (isShort()) {
            NavigationSuiteType.NavigationRail
        } else {
            NavigationSuiteScaffoldDefaults.navigationSuiteType(currentWindowAdaptiveInfoV2())
        },
        navigationSuiteColors = NavigationSuiteDefaults.colors(
            navigationBarContainerColor = theme.surface,
            navigationRailContainerColor = theme.surface,
        ),
        containerColor = theme.background,
        contentColor = theme.foreground,
    ) {
        states.SaveableStateProvider(tab) {
            when (tab) {
                HomeTab.PRAY -> TodayTab(navigator, onChoose)
                HomeTab.LEARN -> LearnTab(navigator)
                HomeTab.JOURNAL -> JournalTab()
            }
        }
    }
    choosing?.let { set -> BeginSheet(set, navigator, onDismiss = { onChoose(null) }) }
}

@Composable
private fun TodayTab(navigator: Navigator, onChoose: (MysterySet) -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val today = model.today
    val set = model.todaySet
    val mysteries = remember(set) { model.content.mysteries(set) }
    var prayed: Map<LocalDate, Int> by remember { mutableStateOf(emptyMap()) }
    val monday = today.minusDays(today.dayOfWeek.value - 1L)
    LaunchedEffect(model.journalRevision, today) {
        prayed = model.entries(monday, monday.plusDays(6)).groupingBy { it.prayedOn }.fold(0) { sum, entry -> sum + entry.decades }
    }

    Screen(
        copy.capitalized(copy.date(today, if (isTextLarge()) "EEEdMMM" else "EEEEdMMMM")),
        actions = {
            IconButton({ navigator.open(Route.Settings()) }) {
                Symbol(R.drawable.ic_settings, stringResource(R.string.settings_title))
            }
        },
    ) { padding ->
        BoxWithConstraints {
            val height = maxHeight - padding.calculateTopPadding()
            Reading(padding, width = if (isWide()) 1000.dp else 680.dp, spacing = 28.dp) {
                val heading: @Composable () -> Unit = {
                    Column {
                        Eyebrow(stringResource(R.string.home_today))
                        Text(copy.set(set), Modifier.semantics { heading() }, style = theme.type.display)
                    }
                }
                val resume: @Composable () -> Unit = {
                    model.prayer?.takeUnless { it.isFinished }?.let { prayer ->
                        LinkCard(
                            R.drawable.ic_rosary,
                            stringResource(R.string.home_resume),
                            stringResource(
                                R.string.home_resume_detail,
                                prayer.step.decade ?: if (prayer.decades == 0) 1 else prayer.decades,
                                copy.setShort(prayer.plan.set),
                            ),
                        ) { navigator.open(Route.Pray) }
                    }
                }
                val artwork = theme.artwork(mysteries.first().id)
                if (isWide()) {
                    resume()
                    Row(horizontalArrangement = Arrangement.spacedBy(32.dp)) {
                        artwork?.let {
                            Box(Modifier.weight(1f), Alignment.TopCenter) {
                                ArtworkFrame(it, Modifier.widthIn(max = minOf(560.dp, height * 0.85f)))
                            }
                        }
                        Column(Modifier.weight(1f), Arrangement.spacedBy(20.dp)) {
                            heading()
                            Mysteries(mysteries)
                            Actions(navigator, onChoose)
                        }
                    }
                } else {
                    heading()
                    resume()
                    artwork?.let {
                        // The button to pray stays in view without scrolling.
                        val share = if (model.prayer == null) 0.36f else 0.22f
                        Box(Modifier.fillMaxWidth(), Alignment.Center) {
                            ArtworkFrame(it, Modifier.widthIn(max = maxOf(140.dp, height * share)))
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                        Mysteries(mysteries)
                        Actions(navigator, onChoose)
                    }
                }
                if (model.settings.auxilium) {
                    LinkCard(
                        R.drawable.ic_cross,
                        stringResource(R.string.auxilium_title),
                        stringResource(R.string.auxilium_today),
                    ) { navigator.open(Route.Auxilium) }
                }
                Week(monday, today, prayed)
                OtherSets(navigator, onChoose)
            }
        }
    }
}

@Composable
private fun Mysteries(mysteries: List<Mystery>) {
    val theme = LocalTheme.current
    val reading = LocalModel.current.readingLocale(LocalContext.current)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        mysteries.forEach { mystery ->
            Row(
                Modifier.semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    "${mystery.order}",
                    Modifier.alignByBaseline(),
                    color = theme.muted,
                    style = theme.type.footnote,
                )
                Text(mystery.title(reading), Modifier.alignByBaseline(), style = theme.type.scripture(18))
            }
        }
    }
}

@Composable
private fun Actions(navigator: Navigator, onChoose: (MysterySet) -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val isListening = model.settings.mode == PrayMode.LISTEN
    Column {
        MainButton(stringResource(R.string.home_pray)) { navigator.begin(model.todaySet) }
        Row(
            Modifier
                .fillMaxWidth()
                .clip(theme.card)
                .clickable { onChoose(model.todaySet) }
                .heightIn(min = 48.dp)
                .padding(horizontal = 12.dp),
            Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
            Alignment.CenterVertically,
        ) {
            Symbol(
                if (isListening) R.drawable.ic_volume_up else R.drawable.ic_touch_app,
                size = 18.dp,
                tint = theme.muted,
            )
            val mode = stringResource(if (isListening) R.string.home_summary_listen else R.string.home_summary_tap)
            Muted("$mode · ${copy.locale(model.settings.prayerLocale)}", Modifier.weight(1f, fill = false))
            Chevron()
        }
    }
}

@Composable
private fun Week(monday: LocalDate, today: LocalDate, prayed: Map<LocalDate, Int>) {
    val theme = LocalTheme.current
    val copy = LocalCopy.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Eyebrow(stringResource(R.string.home_week))
        Row(Modifier.fillMaxWidth()) {
            for (offset in 0L..6L) {
                val day = monday.plusDays(offset)
                val decades = prayed[day]
                val isPrayed = decades != null
                val state = decades?.let { pluralStringResource(R.plurals.journal_decades, it, it) }
                val label = copy.date(day, "EEEEd")
                Column(
                    Modifier.weight(1f).clearAndSetSemantics {
                        contentDescription = label
                        state?.let { stateDescription = it }
                    },
                    Arrangement.spacedBy(6.dp),
                    Alignment.CenterHorizontally,
                ) {
                    Text(
                        copy.weekdayInitial(day),
                        color = if (day == today) theme.foreground else theme.muted,
                        style = theme.type.caption,
                        fontWeight = if (day == today) FontWeight.Bold else null,
                    )
                    Box(
                        Modifier
                            .size(10.dp)
                            .clip(CircleShape)
                            .background(if (isPrayed) theme.accent else Color.Transparent)
                            .border(1.dp, if (isPrayed) theme.accent else theme.faint, CircleShape),
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OtherSets(navigator: Navigator, onChoose: (MysterySet) -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(stringResource(R.string.home_other_sets))
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
            maxItemsInEachRow = 2,
        ) {
            MysterySet.offered(model.settings.luminous).forEach { set ->
                FilterChip(
                    selected = set == model.todaySet,
                    onClick = { onChoose(set) },
                    label = {
                        Text(
                            copy.setShort(set),
                            Modifier.fillMaxWidth(),
                            style = theme.type.callout,
                            textAlign = TextAlign.Center,
                        )
                    },
                    modifier = Modifier.weight(1f).heightIn(min = 48.dp),
                    shape = CircleShape,
                    colors = FilterChipDefaults.filterChipColors(labelColor = theme.foreground),
                )
            }
        }
        TextButton(navigator::beginDecade, Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.home_decade), style = theme.type.headline)
        }
    }
}
