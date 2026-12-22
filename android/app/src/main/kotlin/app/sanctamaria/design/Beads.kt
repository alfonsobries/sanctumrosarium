package app.sanctamaria.design

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.sanctamaria.core.engine.BeadState

private enum class BeadShape { CROSS, LARGE, SMALL }

private class Place(val shape: BeadShape, val isDone: Boolean, val isCurrent: Boolean, val x: Float)

private fun places(state: BeadState): List<Place> {
    var x = 6f
    var previous: BeadShape? = null
    fun place(shape: BeadShape, done: Boolean, current: Boolean): Place {
        // The Our Father bead stands a little apart from the Hail Marys, as on the cord.
        previous?.let { x += if (it != BeadShape.SMALL || shape != BeadShape.SMALL) 15f else 11f }
        previous = shape
        return Place(shape, done, current, x)
    }
    return when (state) {
        is BeadState.Opening -> (0..4).map { index ->
            val shape = when (index) {
                0 -> BeadShape.CROSS
                1 -> BeadShape.LARGE
                else -> BeadShape.SMALL
            }
            place(shape, if (index == 0) state.current != 0 else index <= state.prayed, state.current == index)
        }
        is BeadState.Decade -> (0..10).map { index ->
            if (index == 0) {
                place(
                    BeadShape.LARGE,
                    state.ourFather == BeadState.OurFather.DONE,
                    state.ourFather == BeadState.OurFather.CURRENT,
                )
            } else {
                place(BeadShape.SMALL, index <= state.prayed, state.current == index)
            }
        }
    }
}

/** The beads of the current decade, or of the opening, strung in a line. */
@Composable
fun BeadRow(state: BeadState, modifier: Modifier = Modifier, scale: Float = 1f) {
    val theme = LocalTheme.current
    val places = places(state)
    val width = places.last().x + 6f
    val cord = theme.faint.copy(alpha = 0.55f)
    val looks = places.map { place ->
        val rest = if (place.shape == BeadShape.CROSS) theme.muted else theme.bead
        val color by animateColorAsState(if (place.isCurrent) theme.accent else if (place.isDone) theme.beadDone else rest)
        val emphasis by animateFloatAsState(if (place.isCurrent) 1f else 0f)
        color to emphasis
    }
    Canvas(modifier.size((width * scale).dp, (22 * scale).dp).clearAndSetSemantics {}) {
        val unit = scale.dp.toPx()
        val middle = size.height / 2
        drawLine(cord, Offset(6 * unit, middle), Offset(size.width - 6 * unit, middle), unit)
        places.forEachIndexed { index, place ->
            val (color, emphasis) = looks[index]
            val center = Offset(place.x * unit, middle)
            if (place.shape == BeadShape.CROSS) {
                drawCross(color, center, height = 12 * unit, stroke = 1.75f * unit)
            } else {
                val radius = ((if (place.shape == BeadShape.LARGE) 4.5f else 3f) + emphasis) * unit
                drawCircle(theme.accent.copy(alpha = 0.35f * emphasis), radius + 2.5f * unit, center)
                drawCircle(color, radius, center)
            }
        }
    }
}

private fun DrawScope.drawCross(color: Color, center: Offset, height: Float, stroke: Float) {
    val top = center.y - height / 2
    val arm = height * 0.32f
    drawLine(color, Offset(center.x, top), Offset(center.x, top + height), stroke, StrokeCap.Round)
    val beam = top + height * 0.3f
    drawLine(color, Offset(center.x - arm, beam), Offset(center.x + arm, beam), stroke, StrokeCap.Round)
}

@Composable
fun LatinCross(height: Dp, stroke: Dp, modifier: Modifier = Modifier) {
    val color = LocalTheme.current.accent
    Canvas(modifier.size(height * 0.75f, height + stroke).clearAndSetSemantics {}) {
        drawCross(color, center, height.toPx(), stroke.toPx())
    }
}
