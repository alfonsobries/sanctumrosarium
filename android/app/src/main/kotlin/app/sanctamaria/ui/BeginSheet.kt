package app.sanctamaria.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.design.Card
import app.sanctamaria.design.Divider
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Segments
import kotlinx.coroutines.launch

/** The choices that matter right before praying. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BeginSheet(initial: MysterySet, navigator: Navigator, onDismiss: () -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    val settings = model.settings
    var set by rememberSaveable { mutableStateOf(initial) }
    val sheet = rememberBottomSheetState(SheetValue.Hidden, setOf(SheetValue.Hidden, SheetValue.Expanded))
    val scope = rememberCoroutineScope()

    ModalBottomSheet(onDismiss, sheetState = sheet, containerColor = theme.background, contentColor = theme.foreground) {
        Column(
            Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(20.dp, 0.dp),
            Arrangement.spacedBy(16.dp),
        ) {
            Text(
                stringResource(R.string.options_title),
                Modifier.semantics { heading() },
                style = theme.type.title,
            )
            ModeSegments()
            Card {
                ChoiceRow(
                    stringResource(R.string.options_mysteries),
                    MysterySet.offered(settings.luminous),
                    set,
                    copy::set,
                ) { set = it }
                Divider()
                ChoiceRow(
                    stringResource(R.string.options_language),
                    PrayerLocale.entries,
                    settings.prayerLocale,
                    copy::locale,
                ) { model.update { copy(prayerLocale = it) } }
                Divider()
                ChoiceRow(
                    stringResource(R.string.settings_theme),
                    Appearance.entries,
                    settings.appearance,
                    copy::theme,
                ) { model.update { copy(appearance = it) } }
                OpeningFormRow { Divider() }
            }
            Card {
                SwitchRow(
                    stringResource(R.string.options_guided),
                    settings.guided,
                    stringResource(R.string.options_guided_detail),
                ) { model.update { copy(guided = it) } }
                Divider()
                SwitchRow(
                    stringResource(R.string.options_reading),
                    settings.reading,
                    stringResource(R.string.options_reading_detail),
                ) { model.update { copy(reading = it) } }
            }
        }
        MainButton(stringResource(R.string.options_start), Modifier.padding(20.dp, 12.dp, 20.dp, 16.dp)) {
            scope.launch {
                sheet.hide()
                onDismiss()
                navigator.begin(set)
            }
        }
    }
}

@Composable
fun ModeSegments() {
    val model = LocalModel.current
    val listen = stringResource(R.string.options_listen)
    val tap = stringResource(R.string.options_tap)
    Segments(
        PrayMode.entries,
        model.settings.mode,
        { if (it == PrayMode.LISTEN) listen else tap },
    ) { model.update { copy(mode = it) } }
}

/** How the first three Hail Marys are said, where the language has more than one form. */
@Composable
fun OpeningFormRow(before: @Composable () -> Unit = {}) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val book = model.book(model.settings.prayerLocale)
    if (book.openingForms.size < 2) {
        return
    }
    val form = book.openingForm(model.settings.openingForm)
    before()
    ChoiceRow(stringResource(R.string.settings_opening_form), book.openingForms, form, copy::openingForm) {
        model.update { copy(openingForm = it) }
    }
    Muted(copy.openingFormHint(form), Modifier.padding(16.dp, 0.dp, 16.dp, 12.dp))
}
