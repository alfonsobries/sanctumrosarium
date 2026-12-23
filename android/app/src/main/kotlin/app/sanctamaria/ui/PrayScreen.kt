package app.sanctamaria.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleStartEffect
import app.sanctamaria.R
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.SequenceSection
import app.sanctamaria.core.engine.Step
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LatinCross
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Page
import app.sanctamaria.design.Segments
import app.sanctamaria.design.Symbol
import app.sanctamaria.design.isTextLarge
import app.sanctamaria.model.PrayerModel
import kotlin.math.abs

@Composable
fun PrayScreen(navigator: Navigator) {
    val model = LocalModel.current
    // Kept while the screen leaves, when the prayer is already over.
    val prayer = remember { model.prayer }
    if (prayer == null) {
        LaunchedEffect(Unit) { navigator.back() }
        return
    }
    var asksToLeave by rememberSaveable { mutableStateOf(false) }
    val end = {
        model.endPrayer()
        navigator.home()
    }
    val close = { if (prayer.isFinished || prayer.hasBarelyBegun) end() else asksToLeave = true }

    BackHandler(onBack = close)
    KeepAwake()
    Haptics(prayer)
    LifecycleStartEffect(prayer) {
        prayer.appear()
        onStopOrDispose { if (model.prayer === prayer) prayer.disappear() }
    }
    Page {
        Crossfade(prayer.isFinished, label = "finished") { isFinished ->
            if (isFinished) {
                Finished(prayer.decades, end)
            } else {
                Praying(prayer, close)
            }
        }
    }
    if (asksToLeave) {
        AlertDialog(
            onDismissRequest = { asksToLeave = false },
            title = { Text(stringResource(R.string.pray_leave_title)) },
            text = { Text(stringResource(R.string.pray_leave_detail)) },
            confirmButton = { TextButton(end) { Text(stringResource(R.string.pray_leave)) } },
            dismissButton = { TextButton({ asksToLeave = false }) { Text(stringResource(R.string.pray_stay)) } },
        )
    }
}

@Composable
private fun KeepAwake() {
    val view = LocalView.current
    DisposableEffect(view) {
        view.keepScreenOn = true
        onDispose { view.keepScreenOn = false }
    }
}

/** The announcement and the Our Father are told apart by touch, and the end from both. */
@Composable
private fun Haptics(prayer: PrayerModel) {
    val haptics = LocalHapticFeedback.current
    var felt by remember { mutableIntStateOf(prayer.position) }
    LaunchedEffect(prayer.position, prayer.isFinished) {
        if (prayer.isFinished) {
            haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        } else if (felt != prayer.position) {
            val step = prayer.step
            val isLarge = step.isAnnouncement || step.prayer == PrayerId.OUR_FATHER
            haptics.performHapticFeedback(if (isLarge) HapticFeedbackType.LongPress else HapticFeedbackType.SegmentTick)
        }
        felt = prayer.position
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Praying(prayer: PrayerModel, onClose: () -> Unit) {
    val theme = LocalTheme.current
    val copy = LocalCopy.current
    // Not saved with the screen: the voice may have moved on while there was none.
    val pager = remember(prayer) { PagerState(prayer.position) { prayer.steps.size } }
    LaunchedEffect(pager) { snapshotFlow { pager.settledPage }.collect(prayer::turnTo) }
    LaunchedEffect(prayer.position) {
        val target = prayer.position
        when {
            pager.currentPage == target && !pager.isScrollInProgress -> Unit
            // A jump to another part goes straight there; turning dozens of pages would only distract.
            abs(pager.currentPage - target) <= 1 -> pager.animateScrollToPage(target)
            else -> pager.scrollToPage(target)
        }
    }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = {
                    Column(
                        Modifier.semantics(mergeDescendants = true) { heading() },
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            title(prayer, prayer.step),
                            style = theme.type.footnote.merge(theme.type.material.labelLarge),
                            textAlign = TextAlign.Center,
                            // Two lines fit in the bar until the system's text is very large.
                            maxLines = if (isTextLarge()) 1 else 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            copy.set(prayer.plan.set).uppercase(),
                            color = theme.muted,
                            style = theme.type.material.labelSmall,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                },
                navigationIcon = {
                    IconButton(onClose) { Symbol(R.drawable.ic_close, stringResource(R.string.pray_close)) }
                },
                actions = {
                    GoTo(prayer)
                    Display(prayer)
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        bottomBar = { ControlDock(prayer) },
        containerColor = Color.Transparent,
        contentColor = theme.foreground,
    ) { padding ->
        HorizontalPager(pager, Modifier.fillMaxSize().padding(top = padding.calculateTopPadding())) { index ->
            StepPage(
                prayer,
                index,
                padding.calculateBottomPadding(),
                Modifier.pointerInput(prayer) { detectTapGestures { prayer.advance() } },
            )
        }
    }
}

@Composable
private fun title(prayer: PrayerModel, step: Step): String {
    val model = LocalModel.current
    return prayer.mysteryId(step)?.let { model.content.mystery(it)?.title(prayer.plan.locale) }
        ?: stringResource(if (step.section == Step.Section.CLOSING) R.string.pray_closing else R.string.pray_opening)
}

@Composable
private fun GoTo(prayer: PrayerModel) {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val reading = model.readingLocale(LocalContext.current)
    var isOpen by remember { mutableStateOf(false) }
    Box {
        IconButton({ isOpen = true }) {
            Symbol(R.drawable.ic_format_list_bulleted, stringResource(R.string.pray_go_to))
        }
        DropdownMenu(isOpen, { isOpen = false }, containerColor = theme.surfaceRaised) {
            val current = prayer.sections.lastOrNull { it.start <= prayer.position }
            prayer.sections.forEach { section ->
                val label = when (val kind = section.kind) {
                    SequenceSection.Kind.Opening -> stringResource(R.string.pray_opening)
                    is SequenceSection.Kind.Decade ->
                        "${kind.decade}. ${model.content.mystery(kind.mysteryId)?.title(prayer.plan.locale).orEmpty()}"
                    SequenceSection.Kind.Pope -> stringResource(R.string.pray_for_the_pope)
                    is SequenceSection.Kind.Closing -> model.book(reading).prayer(kind.prayer)?.title.orEmpty()
                }
                DropdownMenuItem(
                    text = { Text(label, style = theme.type.callout) },
                    onClick = {
                        isOpen = false
                        prayer.goTo(section.start)
                    },
                    trailingIcon = {
                        if (section == current) {
                            Symbol(R.drawable.ic_check, size = 20.dp, tint = theme.accent)
                        }
                    },
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Display(prayer: PrayerModel) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val settings = model.settings
    var isOpen by rememberSaveable { mutableStateOf(false) }
    IconButton({ isOpen = true }) { Symbol(R.drawable.ic_text_fields, stringResource(R.string.display_title)) }
    if (!isOpen) {
        return
    }
    ModalBottomSheet(
        { isOpen = false },
        sheetState = rememberBottomSheetState(SheetValue.Hidden, setOf(SheetValue.Hidden, SheetValue.Expanded)),
        containerColor = theme.background,
        contentColor = theme.foreground,
    ) {
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(20.dp, 0.dp, 20.dp, 24.dp),
            Arrangement.spacedBy(12.dp),
        ) {
            Eyebrow(stringResource(R.string.options_mode))
            ModeSegments()
            if (settings.mode == PrayMode.LISTEN && prayer.isListening) {
                Eyebrow(stringResource(R.string.settings_rate))
                Segments(Settings.rates, settings.rate, copy::rate) { model.update { copy(rate = it) } }
            }
            Eyebrow(stringResource(R.string.settings_theme))
            Segments(Appearance.entries, settings.appearance, copy::theme) { model.update { copy(appearance = it) } }
            Eyebrow(stringResource(R.string.settings_text_size))
            Segments(TextSize.entries, settings.textSize, copy::textSize) { model.update { copy(textSize = it) } }
        }
    }
}

@Composable
private fun Finished(decades: Int, onDone: () -> Unit) {
    val type = LocalTheme.current.type
    Box(Modifier.fillMaxSize().safeDrawingPadding(), Alignment.Center) {
        Column(
            Modifier.widthIn(max = 420.dp).fillMaxWidth().padding(32.dp),
            Arrangement.spacedBy(24.dp),
            Alignment.CenterHorizontally,
        ) {
            LatinCross(46.dp, 4.dp)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    stringResource(R.string.pray_done_title),
                    Modifier.semantics { heading() },
                    style = type.title,
                    textAlign = TextAlign.Center,
                )
                Muted(
                    pluralStringResource(R.plurals.pray_done_decades, decades, decades),
                    style = type.callout,
                    align = TextAlign.Center,
                )
            }
            MainButton(stringResource(R.string.pray_done), onClick = onDone)
        }
    }
}
