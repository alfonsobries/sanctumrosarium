package app.sanctamaria.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.sanctamaria.R
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.MainButton
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Page
import app.sanctamaria.design.SecondButton
import app.sanctamaria.design.Segments
import app.sanctamaria.design.Symbol

@Composable
fun WelcomeScreen(onStart: (learns: Boolean) -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val context = LocalContext.current
    val type = LocalTheme.current.type
    val configuration = LocalConfiguration.current
    val device = remember {
        val locale = configuration.locales[0]
        when {
            model.interfaceLanguage(context) == "en" -> PrayerLocale.ENGLISH
            locale.country == "ES" -> PrayerLocale.SPAIN
            else -> PrayerLocale.MEXICO
        }
    }
    val spanish = if (device == PrayerLocale.SPAIN) PrayerLocale.SPAIN else PrayerLocale.MEXICO
    LaunchedEffect(Unit) { model.update { copy(prayerLocale = device) } }

    Page {
        BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding(), Alignment.TopCenter) {
            Column(
                Modifier
                    .verticalScroll(rememberScrollState())
                    .heightIn(min = maxHeight)
                    .widthIn(max = 480.dp)
                    .fillMaxWidth()
                    .padding(24.dp),
                Arrangement.SpaceBetween,
                Alignment.CenterHorizontally,
            ) {
                Spacer(Modifier.height(24.dp))
                Column(
                    Modifier.padding(vertical = 32.dp),
                    Arrangement.spacedBy(8.dp),
                    Alignment.CenterHorizontally,
                ) {
                    Symbol(R.drawable.brand, size = 112.dp, tint = LocalTheme.current.accent)
                    Spacer(Modifier.height(4.dp))
                    Text(
                        stringResource(R.string.onboarding_title),
                        Modifier.semantics { heading() },
                        style = type.display,
                        textAlign = TextAlign.Center,
                    )
                    Muted(stringResource(R.string.onboarding_subtitle), style = type.callout, align = TextAlign.Center)
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Eyebrow(stringResource(R.string.onboarding_language))
                    Spacer(Modifier.height(8.dp))
                    Segments(
                        listOf(spanish, PrayerLocale.ENGLISH, PrayerLocale.LATIN),
                        model.settings.prayerLocale,
                        copy::ownName,
                    ) { model.update { copy(prayerLocale = it) } }
                    Spacer(Modifier.height(32.dp))
                    MainButton(stringResource(R.string.onboarding_know)) { onStart(false) }
                    Spacer(Modifier.height(12.dp))
                    SecondButton(stringResource(R.string.onboarding_learn)) { onStart(true) }
                }
            }
        }
    }
}
