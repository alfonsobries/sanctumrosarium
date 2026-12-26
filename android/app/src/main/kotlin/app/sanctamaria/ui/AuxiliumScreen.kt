package app.sanctamaria.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.audio.PlayerPart
import app.sanctamaria.audio.PlayerStep
import app.sanctamaria.core.audio.QueueTiming
import app.sanctamaria.core.audio.buildAuxiliumQueue
import app.sanctamaria.core.content.Auxilium
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.FillsBar
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Screen
import app.sanctamaria.design.fadesPage
import app.sanctamaria.model.Media

@Composable
fun AuxiliumScreen(navigator: Navigator) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val context = LocalContext.current
    val player = model.player
    val locale = model.settings.prayerLocale
    var reading: Any? by remember { mutableStateOf(null) }
    val isReading = player.queue.let { it != null && it === reading }
    var today by remember { mutableStateOf(model.today) }
    LaunchedEffect(model.today, isReading) {
        // Past midnight, the prayers being read are finished first.
        if (!isReading) {
            today = model.today
        }
    }
    val sections = remember(locale, today) { model.auxilium(locale).sectionsOn(today) }
    val list = rememberLazyListState()
    val dayTitle = copy.capitalized(stringResource(R.string.auxilium_day_title, copy.weekday(today)))
    fun title(section: Auxilium.Section) = copy.auxiliumSection(section.id) ?: dayTitle
    val album = stringResource(R.string.auxilium_today)
    val artist = stringResource(R.string.auxilium_title)

    fun read(index: Int) {
        if (isReading) {
            return player.skipTo(index)
        }
        val pack = Media.Pack.auxilium(context, locale) ?: return
        val rosary = Media.Pack.rosary(context, locale) ?: return
        val timing = QueueTiming(pauseMs = model.settings.pauseSeconds * 1000)
        val queue = buildAuxiliumQueue(sections, pack.manifest, rosary.manifest, timing) ?: return
        val steps = queue.mapIndexed { position, entry ->
            PlayerStep(
                id = entry.id,
                title = title(sections[position]),
                subtitle = null,
                parts = entry.parts.map { part ->
                    PlayerPart(part.file?.let { pack.uri(it) ?: rosary.uri(it) }, part.gapAfterMs, part.durationMs)
                },
                artwork = null,
            )
        }
        player.onStep = null
        player.onEnd = player::stop
        reading = player.start(steps, index, model.settings.rate, album, artist)
    }

    DisposableEffect(Unit) {
        onDispose {
            if (player.queue != null && player.queue === reading) {
                player.stop()
            }
        }
    }
    LaunchedEffect(player.index, isReading) {
        if (isReading) {
            list.animateScrollToItem(player.index + 1)
        }
    }

    Screen(
        stringResource(R.string.auxilium_title),
        navigator::back,
        bottomBar = {
            Box(Modifier.fillMaxWidth().fadesPage().navigationBarsPadding().padding(24.dp, 28.dp, 24.dp, 16.dp), Alignment.Center) {
                val isSounding = isReading && player.isPlaying
                MainButton(
                    stringResource(if (isSounding) R.string.auxilium_pause else R.string.auxilium_listen),
                    Modifier.widthIn(max = 260.dp),
                ) { if (isReading) player.toggle() else read(0) }
            }
        },
    ) { padding ->
        FillsBar(list)
        LazyColumn(
            Modifier.fillMaxSize(),
            list,
            PaddingValues(
                24.dp,
                padding.calculateTopPadding() + 12.dp,
                24.dp + padding.calculateEndPadding(LocalLayoutDirection.current),
                padding.calculateBottomPadding() + 24.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            item {
                Column(Modifier.widthIn(max = 680.dp).fillMaxWidth()) {
                    Eyebrow(album)
                    Text(
                        copy.capitalized(copy.weekday(today)),
                        Modifier.semantics { heading() },
                        style = theme.type.title,
                    )
                }
            }
            itemsIndexed(sections, key = { _, section -> section.id }) { index, section ->
                val isCurrent = isReading && player.index == index
                Row(
                    Modifier.widthIn(max = 680.dp).fillMaxWidth().height(IntrinsicSize.Min),
                    Arrangement.spacedBy(12.dp),
                ) {
                    val mark = if (isCurrent) theme.accent else Color.Transparent
                    Box(Modifier.width(2.dp).fillMaxHeight().background(mark))
                    Column(Modifier.weight(1f), Arrangement.spacedBy(12.dp)) {
                        Eyebrow(
                            title(section),
                            Modifier.clickable { read(index) }.padding(vertical = 12.dp),
                            if (isCurrent) theme.accent else theme.rubric,
                        )
                        section.blocks.forEach { Block(it, locale) }
                    }
                }
            }
        }
    }
}

@Composable
private fun Block(block: Auxilium.Block, locale: PrayerLocale) {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val size = model.settings.textSize
    val style = theme.type.prayer(size, -3)
    val italic = theme.type.prayer(size, -3, italic = true)
    @Composable
    fun Marked(mark: String, text: String) = Text(
        buildAnnotatedString {
            withStyle(SpanStyle(theme.rubric)) { append(mark) }
            append(" $text")
        },
        style = style,
    )
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        when (block) {
            is Auxilium.Block.Versicle -> {
                Marked("℣.", block.call)
                Marked("℟.", block.response)
            }
            is Auxilium.Block.Text -> {
                Text(
                    block.text,
                    color = if (block.isLead) theme.rubric else theme.foreground,
                    style = if (block.isLead) italic else style,
                )
                block.response?.let { Marked("℟.", it) }
            }
            is Auxilium.Block.Litany -> Litany(block.items, style, italic)
            is Auxilium.Block.Prayer -> model.book(locale).prayer(block.prayer)?.let { PrayerLines(it, size) }
        }
    }
}
