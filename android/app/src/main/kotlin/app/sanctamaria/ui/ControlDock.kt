package app.sanctamaria.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.audio.Player
import app.sanctamaria.core.engine.beadsAt
import app.sanctamaria.design.BeadRow
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Symbol
import app.sanctamaria.design.fadesPage
import app.sanctamaria.design.isShort
import app.sanctamaria.model.PrayerModel

/**
 * The controls under the prayer: the decade's beads, and the main action between previous and
 * next. Every action appears once: praying by hand, the main button moves on.
 */
@Composable
fun ControlDock(prayer: PrayerModel) {
    val theme = LocalTheme.current
    val player = LocalModel.current.player
    val isListening = prayer.isListening
    val beads = @Composable {
        Box(
            Modifier.height(32.dp).clip(CircleShape).background(theme.surfaceRaised).padding(horizontal = 12.dp),
            Alignment.Center,
        ) { BeadRow(prayer.steps.beadsAt(prayer.position)) }
    }
    val isShort = isShort()
    val side = if (isShort) 48.dp else 56.dp
    val buttons = @Composable {
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
            SideButton(
                if (isListening) R.drawable.ic_skip_previous else R.drawable.ic_chevron_left,
                stringResource(R.string.pray_previous),
                side,
                prayer.position > 0,
                prayer::previous,
            )
            FilledIconButton(prayer::advance, Modifier.size(if (isShort) 56.dp else 72.dp)) {
                when {
                    !isListening ->
                        Symbol(R.drawable.ic_chevron_right, stringResource(R.string.pray_next), size = 36.dp)
                    player.availability == Player.Availability.LOADING ->
                        CircularProgressIndicator(Modifier.size(28.dp), theme.accentForeground, 3.dp)
                    player.isPlaying -> Symbol(R.drawable.ic_pause, stringResource(R.string.pray_pause), size = 32.dp)
                    else -> Symbol(R.drawable.ic_play_arrow, stringResource(R.string.pray_play), size = 36.dp)
                }
            }
            if (isListening) {
                SideButton(R.drawable.ic_skip_next, stringResource(R.string.pray_next), side, true, prayer::next)
            } else if (!isShort) {
                // Keeps the main button in the middle, where the thumb already looks for it.
                Spacer(Modifier.size(side))
            }
        }
    }
    val modifier = Modifier.fillMaxWidth().fadesPage().navigationBarsPadding()
    if (isShort) {
        Row(
            modifier.padding(24.dp, 16.dp, 24.dp, 4.dp),
            Arrangement.SpaceBetween,
            Alignment.CenterVertically,
        ) {
            beads()
            buttons()
        }
    } else {
        Column(
            modifier.padding(top = 28.dp, bottom = 16.dp),
            Arrangement.spacedBy(12.dp),
            Alignment.CenterHorizontally,
        ) {
            beads()
            buttons()
        }
    }
}

@Composable
private fun SideButton(@DrawableRes icon: Int, label: String, size: Dp, isEnabled: Boolean, onClick: () -> Unit) {
    val theme = LocalTheme.current
    FilledTonalIconButton(
        onClick,
        Modifier.size(size),
        isEnabled,
        colors = IconButtonDefaults.filledTonalIconButtonColors(
            containerColor = theme.surfaceRaised,
            contentColor = theme.foreground,
            disabledContainerColor = theme.surfaceRaised.copy(alpha = 0.6f),
            disabledContentColor = theme.faint,
        ),
    ) { Symbol(icon, label, size = 28.dp) }
}
