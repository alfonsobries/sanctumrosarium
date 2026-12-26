package app.sanctamaria.ui

import android.Manifest
import android.content.Intent
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import app.sanctamaria.BuildConfig
import app.sanctamaria.R
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.SkinId
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.design.Skin
import app.sanctamaria.core.engine.Evangelist
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.ReadingPreference
import app.sanctamaria.design.ArtworkThumbnail
import app.sanctamaria.design.Card
import app.sanctamaria.design.Chevron
import app.sanctamaria.design.Divider
import app.sanctamaria.design.Eyebrow
import app.sanctamaria.design.LocalImage
import app.sanctamaria.design.LocalTheme
import app.sanctamaria.design.Muted
import app.sanctamaria.design.Options
import app.sanctamaria.design.Reading
import app.sanctamaria.design.Screen
import app.sanctamaria.design.Segments
import app.sanctamaria.design.Theme
import app.sanctamaria.design.Type
import app.sanctamaria.design.bleeds
import app.sanctamaria.model.Media
import app.sanctamaria.reminders.Reminders

@Composable
fun SettingsScreen(page: String, navigator: Navigator) {
    val title = stringResource(
        when (page) {
            "voice" -> R.string.settings_voice
            "rosary" -> R.string.settings_rosary_options
            "reminder" -> R.string.settings_reminder
            "devotion" -> R.string.auxilium_title
            "appearances" -> R.string.settings_appearance
            else -> R.string.settings_title
        },
    )
    Screen(title, navigator::back) { padding ->
        Reading(padding) {
            when (page) {
                "voice" -> VoicePage()
                "rosary" -> RosaryPage()
                "reminder" -> ReminderPage()
                "devotion" -> AuxiliumPage()
                "appearances" -> AppearancePage()
                else -> IndexPage { navigator.open(Route.Settings(it)) }
            }
        }
    }
}

@Composable
private fun Group(title: String? = null, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        title?.let { Eyebrow(it) }
        Card(content = content)
        footer?.let { Muted(it, Modifier.padding(horizontal = 16.dp)) }
    }
}

@Composable
private fun IndexPage(onOpen: (String) -> Unit) {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val settings = model.settings
    val off = stringResource(R.string.settings_off)
    Group(stringResource(R.string.settings_prayer)) {
        ChoiceRow(
            stringResource(R.string.settings_language),
            PrayerLocale.entries,
            settings.prayerLocale,
            copy::locale,
            R.drawable.ic_translate,
        ) { model.update { copy(prayerLocale = it) } }
        Divider()
        val voice = if (settings.mode == PrayMode.LISTEN) {
            "${stringResource(R.string.options_listen)} · ${copy.rate(settings.rate)}"
        } else {
            stringResource(R.string.options_tap)
        }
        SettingRow(
            stringResource(R.string.settings_voice),
            voice,
            R.drawable.ic_graphic_eq,
            onClick = { onOpen("voice") },
        ) { Chevron() }
        Divider()
        SettingRow(
            stringResource(R.string.settings_rosary_options),
            stringResource(R.string.settings_rosary_options_detail),
            R.drawable.ic_rosary,
            onClick = { onOpen("rosary") },
        ) { Chevron() }
    }
    Group(stringResource(R.string.reminders_title)) {
        SettingRow(
            stringResource(R.string.settings_reminder),
            if (settings.rosaryReminder) copy.time(settings.rosaryReminderAt) else off,
            R.drawable.ic_notifications,
            onClick = { onOpen("reminder") },
        ) { Chevron() }
    }
    Group(stringResource(R.string.settings_devotions)) {
        SettingRow(
            stringResource(R.string.auxilium_title),
            if (settings.auxilium) stringResource(R.string.settings_on) else off,
            R.drawable.ic_shield,
            onClick = { onOpen("devotion") },
        ) { Chevron() }
    }
    Group(stringResource(R.string.settings_appearance)) {
        SettingRow(
            copy.skin(settings.skin),
            stringResource(R.string.settings_appearance_detail),
            R.drawable.ic_palette,
            onClick = { onOpen("appearances") },
        ) { Chevron() }
    }
    About()
}

/** The website's pages and the app's version, at the foot of the settings. */
@Composable
private fun About() {
    val links = LocalUriHandler.current
    val isEnglish = LocalModel.current.interfaceLanguage(LocalContext.current) == "en"
    val pages = listOf(
        Triple(R.string.settings_about_website, R.drawable.ic_public, "" to ""),
        Triple(R.string.settings_about_help, R.drawable.ic_volunteer_activism, "help/" to "ayudar/"),
        Triple(R.string.settings_about_support, R.drawable.ic_support, "support/" to "soporte/"),
        Triple(R.string.settings_about_privacy, R.drawable.ic_policy, "privacy/" to "privacidad/"),
        Triple(R.string.settings_about_terms, R.drawable.ic_description, "terms/" to "terminos/"),
    )
    Group(stringResource(R.string.settings_about)) {
        pages.forEachIndexed { index, (title, icon, path) ->
            if (index > 0) {
                Divider()
            }
            SettingRow(stringResource(title), icon = icon, onClick = {
                links.openUri("https://sanctumrosarium.app/${if (isEnglish) path.first else "es/${path.second}"}")
            })
        }
    }
    Muted(
        stringResource(R.string.settings_about_version, BuildConfig.VERSION_NAME),
        Modifier.fillMaxWidth(),
        align = TextAlign.Center,
    )
}

@Composable
private fun VoicePage() {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val none = stringResource(R.string.settings_none)
    val pauses = listOf(1, 3, 5, 10).associateWith { pluralStringResource(R.plurals.settings_seconds, it, it) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(stringResource(R.string.settings_mode))
        ModeSegments()
    }
    Group(stringResource(R.string.settings_pause)) {
        Options(listOf(0) + pauses.keys, model.settings.pauseSeconds, { pauses[it] ?: none }) {
            model.update { copy(pauseSeconds = it) }
        }
    }
    Group(stringResource(R.string.settings_rate)) {
        Options(Settings.rates, model.settings.rate, copy::rate) { model.update { copy(rate = it) } }
    }
}

@Composable
private fun RosaryPage() {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val settings = model.settings
    val rotate = stringResource(R.string.settings_gospel_rotate)
    val fixed = Evangelist.entries.associateWith { stringResource(R.string.settings_gospel_fixed, copy.evangelist(it)) }
    Group(stringResource(R.string.settings_readings), stringResource(R.string.settings_gospel_hint)) {
        SwitchRow(
            stringResource(R.string.options_reading),
            settings.reading,
            stringResource(R.string.options_reading_detail),
        ) { model.update { copy(reading = it) } }
        Divider()
        ChoiceRow(
            stringResource(R.string.settings_gospel),
            listOf(ReadingPreference.Rotate) + Evangelist.entries.map(::ReadingPreference),
            settings.gospel,
            { fixed[it.evangelist] ?: rotate },
            isEnabled = settings.reading,
        ) { model.update { copy(gospel = it) } }
    }
    Group(stringResource(R.string.settings_calendar)) {
        SwitchRow(
            stringResource(R.string.settings_luminous),
            settings.luminous,
            stringResource(if (settings.luminous) R.string.settings_luminous_on else R.string.settings_luminous_off),
        ) { model.update { copy(luminous = it) } }
    }
    Group(stringResource(R.string.settings_optional)) {
        OpeningFormRow()
        if (model.book(settings.prayerLocale).openingForms.size > 1) {
            Divider()
        }
        SwitchRow(stringResource(R.string.settings_fatima), settings.fatimaPrayer) {
            model.update { copy(fatimaPrayer = it) }
        }
        Divider()
        SwitchRow(stringResource(R.string.settings_pope), settings.prayerForThePope) {
            model.update { copy(prayerForThePope = it) }
        }
        Divider()
        SwitchRow(stringResource(R.string.settings_litany), settings.litany) { model.update { copy(litany = it) } }
    }
    Group(stringResource(R.string.settings_learning)) {
        SwitchRow(
            stringResource(R.string.options_guided),
            settings.guided,
            stringResource(R.string.options_guided_detail),
        ) { model.update { copy(guided = it) } }
    }
}

/** A daily reminder's switch and time. Turning it on is when the system asks for permission. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ReminderRows(isOn: Boolean, minutes: Int, onChange: (Boolean) -> Unit, onTime: (Int) -> Unit) {
    val context = LocalContext.current
    val copy = LocalCopy.current
    val theme = LocalTheme.current
    var isAllowed by remember { mutableStateOf(Reminders.isAllowed(context)) }
    var picksTime by rememberSaveable { mutableStateOf(false) }
    val asking = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        isAllowed = Reminders.isAllowed(context)
    }
    LifecycleResumeEffect(Unit) {
        isAllowed = Reminders.isAllowed(context)
        onPauseOrDispose {}
    }
    SwitchRow(stringResource(R.string.reminders_daily), isOn) {
        onChange(it)
        if (it && !isAllowed && Build.VERSION.SDK_INT >= 33) {
            asking.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    if (!isOn) {
        return
    }
    Divider()
    SettingRow(stringResource(R.string.reminders_time), copy.time(minutes), onClick = { picksTime = true })
    if (!isAllowed) {
        Divider()
        SettingRow(
            stringResource(R.string.reminders_open_settings),
            stringResource(R.string.reminders_denied),
            onClick = {
                context.startActivity(
                    Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName),
                )
            },
        ) { Chevron() }
    }
    if (picksTime) {
        val state = rememberTimePickerState(minutes / 60, minutes % 60)
        AlertDialog(
            onDismissRequest = { picksTime = false },
            title = { Text(stringResource(R.string.reminders_time), style = theme.type.headline) },
            text = { TimePicker(state) },
            confirmButton = {
                TextButton({
                    onTime(state.hour * 60 + state.minute)
                    picksTime = false
                }) { Text(stringResource(R.string.settings_done)) }
            },
            dismissButton = { TextButton({ picksTime = false }) { Text(stringResource(R.string.common_cancel)) } },
        )
    }
}

@Composable
private fun ReminderPage() {
    val model = LocalModel.current
    Group(footer = stringResource(R.string.reminders_hint)) {
        ReminderRows(
            model.settings.rosaryReminder,
            model.settings.rosaryReminderAt,
            { model.update { copy(rosaryReminder = it) } },
            { model.update { copy(rosaryReminderAt = it) } },
        )
    }
}

@Composable
private fun AuxiliumPage() {
    val model = LocalModel.current
    val theme = LocalTheme.current
    val links = LocalUriHandler.current
    val settings = model.settings
    val auxilium = model.auxilium(settings.prayerLocale)
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.auxilium_what), style = theme.type.body)
        Text(stringResource(R.string.auxilium_membership), style = theme.type.body)
        Muted(stringResource(R.string.auxilium_approval))
    }
    Group {
        SwitchRow(
            stringResource(R.string.auxilium_enable),
            settings.auxilium,
            stringResource(R.string.auxilium_enable_detail),
        ) { model.update { copy(auxilium = it) } }
        if (settings.auxilium) {
            Divider()
            ReminderRows(
                settings.auxiliumReminder,
                settings.auxiliumReminderAt,
                { model.update { copy(auxiliumReminder = it) } },
                { model.update { copy(auxiliumReminderAt = it) } },
            )
        }
    }
    Group(stringResource(R.string.auxilium_links)) {
        val pages = listOf(
            R.string.auxilium_site to auxilium.links.home,
            R.string.auxilium_requirements to auxilium.links.requirements,
            R.string.auxilium_faq to auxilium.links.faq,
            R.string.auxilium_booklet to auxilium.source.url,
        )
        pages.forEachIndexed { index, (title, url) ->
            if (index > 0) {
                Divider()
            }
            SettingRow(stringResource(title), onClick = { links.openUri(url) })
        }
    }
    Column {
        Eyebrow(stringResource(R.string.auxilium_sources))
        auxilium.sources.forEach { Source(it) }
    }
}

@Composable
private fun AppearancePage() {
    val model = LocalModel.current
    val copy = LocalCopy.current
    val haptics = LocalHapticFeedback.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Eyebrow(stringResource(R.string.settings_skin))
        Row(
            Modifier.bleeds(20.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp).selectableGroup(),
            Arrangement.spacedBy(12.dp),
        ) {
            SkinId.entries.forEach { id ->
                SkinPreview(id, model.settings.skin == id) {
                    haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                    model.update { copy(skin = id) }
                }
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(stringResource(R.string.settings_theme))
        Segments(Appearance.entries, model.settings.appearance, copy::theme) {
            model.update { copy(appearance = it) }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(stringResource(R.string.settings_text_size))
        Segments(TextSize.entries, model.settings.textSize, copy::textSize) { model.update { copy(textSize = it) } }
    }
}

/** A small page of the prayer drawn in a skin, so each style is chosen by sight. */
@Composable
private fun SkinPreview(id: SkinId, isSelected: Boolean, onSelect: () -> Unit) {
    val current = LocalTheme.current
    val copy = LocalCopy.current
    val assets = LocalContext.current.assets
    val theme = remember(id, current.isDark) {
        val skin = Skin.of(id)
        Theme(skin, current.isDark, Type(skin, assets))
    }
    val name = copy.skin(id)
    val shape = RoundedCornerShape((minOf(theme.skin.radius, 20) + 4).dp)
    val scale = LocalDensity.current.fontScale
    // Drawn at one size: it is a picture of a page, not text to read.
    fun sample(style: TextStyle, size: Int) =
        style.copy(fontSize = (size / scale).sp, lineHeight = (size * 1.2f / scale).sp)
    Column(
        Modifier.clip(shape).selectable(isSelected, role = Role.RadioButton, onClick = onSelect).padding(bottom = 8.dp),
        Arrangement.spacedBy(8.dp),
        Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier
                .size(132.dp, 220.dp)
                .clip(shape)
                .background(theme.background)
                .border(if (isSelected) 2.dp else 1.dp, if (isSelected) theme.accent else theme.border, shape)
                .clearAndSetSemantics { contentDescription = name },
        ) {
            theme.skin.texture?.let { LocalImage(Media.texture(it, theme.isDark), Modifier.fillMaxSize()) }
            Column(Modifier.padding(12.dp), Arrangement.spacedBy(8.dp)) {
                Text(
                    copy.set(MysterySet.JOYFUL),
                    color = theme.foreground,
                    style = sample(theme.type.display, 17),
                    maxLines = 2,
                )
                val artwork = theme.artwork("joyful-1-annunciation")
                if (artwork == null) {
                    Text(
                        "Ave Maria, gratia plena, Dominus tecum.",
                        Modifier.weight(1f),
                        color = theme.foreground,
                        style = sample(theme.type.scripture(14), 14),
                    )
                } else {
                    val corner = RoundedCornerShape(minOf(theme.skin.radius, 14).dp)
                    ArtworkThumbnail(artwork, Modifier.weight(1f).fillMaxWidth().clip(corner))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                    repeat(5) {
                        val color = if (it < 2) theme.beadDone else theme.bead
                        Box(Modifier.size(8.dp).clip(CircleShape).background(color))
                    }
                    Spacer(Modifier.weight(1f))
                    Box(Modifier.size(20.dp).clip(CircleShape).background(theme.accent))
                }
            }
        }
        Text(
            name,
            Modifier.semantics {},
            color = if (isSelected) current.foreground else current.muted,
            style = current.type.footnote,
            fontWeight = if (isSelected) FontWeight.SemiBold else null,
        )
    }
}
