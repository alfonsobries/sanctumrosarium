package app.sanctamaria.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Options
import app.sanctamaria.design.Symbol

/** A row of settings: a title, what it is set to, and what a tap does. */
@Composable
fun SettingRow(
    title: String,
    detail: String? = null,
    @DrawableRes icon: Int? = null,
    isEnabled: Boolean = true,
    onClick: (() -> Unit)? = null,
    trailing: @Composable () -> Unit = {},
) {
    val theme = LocalTheme.current
    Row(
        Modifier
            .fillMaxWidth()
            .then(if (onClick == null) Modifier else Modifier.clickable(isEnabled, onClick = onClick))
            .heightIn(min = 56.dp)
            .padding(16.dp, 10.dp),
        Arrangement.spacedBy(16.dp),
        Alignment.CenterVertically,
    ) {
        icon?.let { Symbol(it, tint = theme.accent) }
        Column(Modifier.weight(1f)) {
            Text(title, color = if (isEnabled) theme.foreground else theme.faint, style = theme.type.callout)
            detail?.let { Muted(it) }
        }
        trailing()
    }
}

@Composable
fun SwitchRow(title: String, isOn: Boolean, detail: String? = null, onChange: (Boolean) -> Unit) {
    val theme = LocalTheme.current
    Row(
        Modifier
            .fillMaxWidth()
            .toggleable(isOn, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = 56.dp)
            .padding(16.dp, 10.dp),
        Arrangement.spacedBy(16.dp),
        Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = theme.type.callout)
            detail?.let { Muted(it) }
        }
        Switch(isOn, null)
    }
}

/** A setting with several values, chosen in a dialog as in the system's own settings. */
@Composable
fun <T> ChoiceRow(
    title: String,
    options: List<T>,
    selected: T,
    label: (T) -> String,
    @DrawableRes icon: Int? = null,
    isEnabled: Boolean = true,
    onSelect: (T) -> Unit,
) {
    var isOpen by rememberSaveable { mutableStateOf(false) }
    SettingRow(title, label(selected), icon, isEnabled, onClick = { isOpen = true })
    if (isOpen) {
        AlertDialog(
            onDismissRequest = { isOpen = false },
            confirmButton = { TextButton({ isOpen = false }) { Text(stringResource(R.string.common_cancel)) } },
            title = { Text(title, style = LocalTheme.current.type.headline) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Options(options, selected, label) {
                        isOpen = false
                        onSelect(it)
                    }
                }
            },
        )
    }
}
