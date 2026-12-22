package app.sanctamaria.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.content.Lesson
import app.sanctamaria.core.engine.BeadState
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.design.BeadRow
import app.sanctamaria.design.Card
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LatinCross
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Page
import app.sanctamaria.design.Reading
import app.sanctamaria.design.SourceLink
import app.sanctamaria.design.Symbol
import kotlinx.coroutines.launch

/** How to pray the Rosary, one idea per page. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LessonScreen(navigator: Navigator) {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val lesson = model.learn(LocalContext.current).howToPray
    val pager = rememberPagerState { lesson.pages.size }
    val scope = rememberCoroutineScope()
    fun turn(page: Int) {
        scope.launch { pager.animateScrollToPage(page) }
    }
    val isLast = pager.targetPage == lesson.pages.lastIndex

    BackHandler(pager.currentPage > 0) { turn(pager.currentPage - 1) }
    Page {
        Scaffold(
            topBar = {
                CenterAlignedTopAppBar(
                    title = {
                        val label = stringResource(R.string.learn_lesson_of, pager.targetPage + 1, lesson.pages.size)
                        Row(
                            Modifier.clearAndSetSemantics { contentDescription = label },
                            Arrangement.spacedBy(6.dp),
                        ) {
                            lesson.pages.indices.forEach {
                                val color = if (it <= pager.targetPage) theme.accent else theme.bead
                                Box(Modifier.size(26.dp, 4.dp).clip(CircleShape).background(color))
                            }
                        }
                    },
                    navigationIcon = {
                        IconButton(navigator::back) {
                            Symbol(R.drawable.ic_close, stringResource(R.string.common_close))
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                )
            },
            bottomBar = {
                Box(Modifier.fillMaxWidth().navigationBarsPadding().padding(24.dp, 8.dp), Alignment.Center) {
                    Column(Modifier.widthIn(max = 480.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        if (isLast) {
                            MainButton(stringResource(R.string.learn_pray_now)) {
                                model.update { copy(guided = true) }
                                navigator.begin(model.todaySet)
                            }
                            TextButton(navigator::back, Modifier.heightIn(min = 48.dp)) {
                                Text(stringResource(R.string.learn_finish), style = theme.type.headline)
                            }
                        } else {
                            MainButton(stringResource(R.string.learn_next)) { turn(pager.targetPage + 1) }
                        }
                    }
                }
            },
            containerColor = Color.Transparent,
            contentColor = theme.foreground,
        ) { padding ->
            HorizontalPager(pager, Modifier.fillMaxSize()) { LessonPage(lesson, it, padding) }
        }
    }
}

@Composable
private fun LessonPage(lesson: Lesson, index: Int, padding: androidx.compose.foundation.layout.PaddingValues) {
    val theme = LocalTheme.current
    val page = lesson.pages[index]
    Reading(padding, spacing = 28.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Eyebrow(lesson.title)
            Text(page.title, Modifier.semantics { heading() }, style = theme.type.display)
        }
        page.figure?.let { Box(Modifier.fillMaxWidth(), Alignment.Center) { Figure(it) } }
        Text(page.body, style = theme.type.body)
        page.quote?.let { quote ->
            Row(Modifier.height(IntrinsicSize.Min), Arrangement.spacedBy(14.dp)) {
                Box(Modifier.width(2.dp).fillMaxHeight().background(theme.accent))
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(quote.text, style = theme.type.scripture(19, italic = true))
                    Muted(quote.cite)
                }
            }
        }
        if (index == lesson.pages.lastIndex) {
            SourceLink("${stringResource(R.string.learn_source)}: ${lesson.source.title}", lesson.source.url)
        }
    }
}

@Composable
private fun Figure(figure: Lesson.Figure) {
    val theme = LocalTheme.current
    val copy = LocalCopy.current
    when (figure) {
        Lesson.Figure.CROSS -> LatinCross(74.dp, 6.dp)
        Lesson.Figure.OPENING -> BeadRow(BeadState.Opening(prayed = 4, current = null), scale = 2.4f)
        Lesson.Figure.DECADE ->
            BeadRow(BeadState.Decade(BeadState.OurFather.DONE, prayed = 10, current = null), scale = 2f)
        Lesson.Figure.SETS -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            MysterySet.entries.forEach { set ->
                Card {
                    Row(Modifier.padding(16.dp, 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Box(Modifier.size(8.dp).clip(CircleShape).background(theme.accent))
                        Text(copy.set(set), style = theme.type.callout)
                    }
                }
            }
        }
    }
}
