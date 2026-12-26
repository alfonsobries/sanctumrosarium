package app.sanctamaria.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.sanctamaria.R

/** Enough width for two columns: tablets, unfolded phones and phones lying down. */
@Composable
fun isWide(from: Dp = 600.dp): Boolean = LocalWindowInfo.current.containerDpSize.width >= from

/** A phone lying down: what does not scroll has to stay thin. */
@Composable
fun isShort(): Boolean = LocalWindowInfo.current.containerDpSize.height < 480.dp

/** Text large enough that several labels no longer fit side by side. */
@Composable
fun isTextLarge(): Boolean = LocalDensity.current.fontScale >= 1.5f

@Composable
fun Symbol(
    @DrawableRes id: Int,
    label: String? = null,
    size: Dp = 24.dp,
    tint: Color = LocalContentColor.current,
) = Icon(painterResource(id), label, Modifier.size(size), tint)

/** A small heading above a group. */
@Composable
fun Eyebrow(text: String, modifier: Modifier = Modifier, color: Color = LocalTheme.current.muted) = Text(
    text.uppercase(),
    modifier.semantics { heading() },
    color = color,
    style = LocalTheme.current.type.eyebrow,
)

@Composable
fun Muted(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = LocalTheme.current.type.footnote,
    align: TextAlign? = null,
) = Text(text, modifier, color = LocalTheme.current.muted, style = style, textAlign = align)

/** The one main action of a screen. */
@Composable
fun MainButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Button(onClick, modifier.fillMaxWidth().heightIn(min = 56.dp)) {
        Text(text, style = LocalTheme.current.type.headline, textAlign = TextAlign.Center)
    }
}

@Composable
fun SecondButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    OutlinedButton(onClick, modifier.fillMaxWidth().heightIn(min = 56.dp)) {
        Text(
            text,
            color = LocalTheme.current.foreground,
            style = LocalTheme.current.type.headline,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
fun Card(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val theme = LocalTheme.current
    Column(modifier.fillMaxWidth().clip(theme.card).background(theme.surface), content = content)
}

/** A card that leads somewhere. */
@Composable
fun LinkCard(@DrawableRes icon: Int, title: String, detail: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Card(modifier) {
        Row(
            Modifier.fillMaxWidth().clickable(onClick = onClick).padding(16.dp),
            Arrangement.spacedBy(16.dp),
            Alignment.CenterVertically,
        ) {
            Symbol(icon, tint = LocalTheme.current.accent)
            Column(Modifier.weight(1f)) {
                Text(title, style = LocalTheme.current.type.headline)
                Muted(detail)
            }
            Chevron()
        }
    }
}

@Composable
fun Chevron() = Symbol(R.drawable.ic_chevron_right, size = 20.dp, tint = LocalTheme.current.faint)

@Composable
fun Divider() = HorizontalDivider(Modifier.padding(start = 16.dp), color = LocalTheme.current.border)

/** A link to a page outside the app. */
@Composable
fun SourceLink(text: String, url: String) {
    val links = LocalUriHandler.current
    Text(
        text,
        Modifier
            .clickable { links.openUri(url) }
            .heightIn(min = 48.dp)
            .padding(vertical = 6.dp),
        color = LocalTheme.current.accent,
        style = LocalTheme.current.type.caption,
    )
}

@Composable
fun <T> Segments(options: List<T>, selected: T, label: (T) -> String, modifier: Modifier = Modifier, onSelect: (T) -> Unit) {
    val theme = LocalTheme.current
    if (isTextLarge()) {
        Card(modifier) { Options(options, selected, label, onSelect) }
        return
    }
    SingleChoiceSegmentedButtonRow(modifier.fillMaxWidth()) {
        options.forEachIndexed { index, option ->
            SegmentedButton(
                selected = option == selected,
                onClick = { onSelect(option) },
                shape = SegmentedButtonDefaults.itemShape(index, options.size),
                modifier = Modifier.heightIn(min = 48.dp),
                colors = SegmentedButtonDefaults.colors(
                    inactiveContainerColor = Color.Transparent,
                    activeBorderColor = theme.faint,
                    inactiveBorderColor = theme.faint,
                ),
                icon = {},
            ) {
                Text(label(option), maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
            }
        }
    }
}

private val LocalIsUnderBar = staticCompositionLocalOf<MutableState<Boolean>> { mutableStateOf(false) }

/** Fills the bar while content is under it, however it got there: a finger, the voice or a restored position. */
@Composable
fun FillsBar(scroll: ScrollableState) {
    val isUnderBar = LocalIsUnderBar.current
    LaunchedEffect(scroll) { snapshotFlow { scroll.canScrollBackward }.collect { isUnderBar.value = it } }
}

/** A screen with its bar, over the skin's page and edge to edge. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Screen(
    title: String,
    onBack: (() -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) {
    val theme = LocalTheme.current
    val isUnderBar = remember { mutableStateOf(false) }
    val bar by animateColorAsState(if (isUnderBar.value) theme.surface else theme.surface.copy(alpha = 0f))
    Page {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = {
                        Text(
                            title,
                            Modifier.semantics { heading() },
                            style = if (onBack == null) theme.type.title else theme.type.headline,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    navigationIcon = { onBack?.let { BackButton(it) } },
                    actions = actions,
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = bar),
                )
            },
            bottomBar = bottomBar,
            containerColor = Color.Transparent,
            contentColor = theme.foreground,
        ) { padding -> CompositionLocalProvider(LocalIsUnderBar provides isUnderBar) { content(padding) } }
    }
}

@Composable
fun BackButton(onBack: () -> Unit) =
    IconButton(onBack) { Symbol(R.drawable.ic_arrow_back, stringResource(R.string.back)) }

/** The room a bar at the bottom needs, with the page fading out under it. */
@Composable
fun Modifier.fadesPage(): Modifier {
    val page = LocalTheme.current.background
    // Long texts fade out under the controls instead of running behind them.
    return background(Brush.verticalGradient(0f to page.copy(alpha = 0f), 0.3f to page.copy(alpha = 0.97f)))
}

/** Lets a row that scrolls sideways reach the edges of a [Reading] column. */
fun Modifier.bleeds(margin: Dp): Modifier = layout { measurable, constraints ->
    val extra = margin.roundToPx() * 2
    val placeable = measurable.measure(constraints.copy(maxWidth = constraints.maxWidth + extra))
    layout(placeable.width - extra, placeable.height) { placeable.place(-extra / 2, 0) }
}

/** A scrolling column of readable width, centred on wide displays. */
@Composable
fun Reading(
    padding: PaddingValues,
    width: Dp = 680.dp,
    spacing: Dp = 24.dp,
    content: @Composable ColumnScope.() -> Unit,
) {
    val scroll = rememberScrollState()
    FillsBar(scroll)
    Box(Modifier.fillMaxSize().verticalScroll(scroll).padding(padding), Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = width).fillMaxWidth().padding(20.dp, 12.dp, 20.dp, 32.dp),
            Arrangement.spacedBy(spacing),
            content = content,
        )
    }
}

/** Every value of a setting in sight. */
@Composable
fun <T> Options(options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit) {
    val theme = LocalTheme.current
    Column(Modifier.selectableGroup()) {
        options.forEach { option ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .selectable(option == selected, role = Role.RadioButton, onClick = { onSelect(option) })
                    .heightIn(min = 48.dp)
                    .padding(horizontal = 16.dp),
                Arrangement.spacedBy(16.dp),
                Alignment.CenterVertically,
            ) {
                RadioButton(option == selected, null)
                Text(label(option), color = theme.foreground, style = theme.type.callout)
            }
        }
    }
}
