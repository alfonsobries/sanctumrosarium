package app.sanctamaria.model

import android.content.Context
import android.text.format.DateFormat
import androidx.annotation.StringRes
import app.sanctamaria.R
import app.sanctamaria.core.content.Mystery
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.SkinId
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.engine.Evangelist
import app.sanctamaria.core.engine.GuideNote
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.OpeningForm
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.Step
import java.text.NumberFormat
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Copy that depends on a value, and how dates and numbers are written. */
class Copy(private val context: Context, private val app: AppModel) {
    /** The device's region with the interface's language, for dates. */
    private val locale: Locale =
        context.resources.configuration.locales.getFirstMatch(arrayOf("es", "en"))
            ?.takeIf { it.language == app.interfaceLanguage(context) }
            ?: Locale.forLanguageTag(app.interfaceLanguage(context))

    fun text(@StringRes id: Int, vararg values: Any): String = context.getString(id, *values)

    fun set(set: MysterySet) = text(
        when (set) {
            MysterySet.JOYFUL -> R.string.sets_joyful
            MysterySet.LUMINOUS -> R.string.sets_luminous
            MysterySet.SORROWFUL -> R.string.sets_sorrowful
            MysterySet.GLORIOUS -> R.string.sets_glorious
        },
    )

    fun setShort(set: MysterySet) = text(
        when (set) {
            MysterySet.JOYFUL -> R.string.set_short_joyful
            MysterySet.LUMINOUS -> R.string.set_short_luminous
            MysterySet.SORROWFUL -> R.string.set_short_sorrowful
            MysterySet.GLORIOUS -> R.string.set_short_glorious
        },
    )

    fun locale(locale: PrayerLocale) = text(
        when (locale) {
            PrayerLocale.MEXICO -> R.string.locales_es_mx
            PrayerLocale.SPAIN -> R.string.locales_es_es
            PrayerLocale.ENGLISH -> R.string.locales_en_us
            PrayerLocale.LATIN -> R.string.locales_la
        },
    )

    /** How a language of the prayers calls itself. */
    fun ownName(locale: PrayerLocale): String = when (locale) {
        PrayerLocale.MEXICO, PrayerLocale.SPAIN -> "Español"
        PrayerLocale.ENGLISH -> "English"
        PrayerLocale.LATIN -> "Latina"
    }

    fun evangelist(evangelist: Evangelist) = text(
        when (evangelist) {
            Evangelist.MATTHEW -> R.string.evangelists_matthew
            Evangelist.MARK -> R.string.evangelists_mark
            Evangelist.LUKE -> R.string.evangelists_luke
            Evangelist.JOHN -> R.string.evangelists_john
        },
    )

    fun guide(note: GuideNote) = text(
        when (note) {
            GuideNote.SIGN_OF_THE_CROSS -> R.string.guide_sign_of_the_cross
            GuideNote.CREED -> R.string.guide_creed
            GuideNote.OPENING_OUR_FATHER -> R.string.guide_opening_our_father
            GuideNote.OPENING_HAIL_MARY -> R.string.guide_opening_hail_mary
            GuideNote.OPENING_VIRTUES -> R.string.guide_opening_virtues
            GuideNote.OPENING_GLORY -> R.string.guide_opening_glory
            GuideNote.ANNOUNCE -> R.string.guide_announce
            GuideNote.READING -> R.string.guide_reading
            GuideNote.OUR_FATHER -> R.string.guide_our_father
            GuideNote.HAIL_MARY -> R.string.guide_hail_mary
            GuideNote.GLORY -> R.string.guide_glory
            GuideNote.FATIMA -> R.string.guide_fatima
            GuideNote.HAIL_HOLY_QUEEN -> R.string.guide_hail_holy_queen
            GuideNote.LITANY -> R.string.guide_litany
            GuideNote.CLOSING_PRAYER -> R.string.guide_closing_prayer
            GuideNote.POPE -> R.string.guide_pope
        },
    )

    fun skin(skin: SkinId) = text(
        when (skin) {
            SkinId.SILENCE -> R.string.settings_skins_silence
            SkinId.SIMPLE -> R.string.settings_skins_simple
            SkinId.MAYORES -> R.string.settings_skins_mayores
            SkinId.TRAZO -> R.string.settings_skins_trazo
            SkinId.MANUSCRIPT -> R.string.settings_skins_manuscript
            SkinId.GLASS -> R.string.settings_skins_glass
            SkinId.MAESTROS -> R.string.settings_skins_maestros
            SkinId.GUADALUPANA -> R.string.settings_skins_guadalupana
            SkinId.KIDS -> R.string.settings_skins_kids
        },
    )

    fun theme(theme: Appearance) = text(
        when (theme) {
            Appearance.SYSTEM -> R.string.settings_themes_system
            Appearance.LIGHT -> R.string.settings_themes_light
            Appearance.DARK -> R.string.settings_themes_dark
        },
    )

    fun textSize(size: TextSize) = text(
        when (size) {
            TextSize.REGULAR -> R.string.settings_text_sizes_regular
            TextSize.LARGE -> R.string.settings_text_sizes_large
            TextSize.LARGER -> R.string.settings_text_sizes_larger
        },
    )

    fun openingForm(form: OpeningForm) = text(
        when (form) {
            OpeningForm.STANDARD -> R.string.settings_opening_forms_standard
            OpeningForm.THREE_VIRTUES -> R.string.settings_opening_forms_three_virtues
        },
    )

    fun openingFormHint(form: OpeningForm) = text(
        when (form) {
            OpeningForm.STANDARD -> R.string.settings_opening_form_hints_standard
            OpeningForm.THREE_VIRTUES -> R.string.settings_opening_form_hints_three_virtues
        },
    )

    /** Null for the prayer proper to a weekday, which is named after it. */
    fun auxiliumSection(id: String): String? = when (id) {
        "opening" -> R.string.auxilium_sections_opening
        "offering" -> R.string.auxilium_sections_offering
        "saint-michael" -> R.string.auxilium_sections_saint_michael
        "guardian-angel" -> R.string.auxilium_sections_guardian_angel
        "our-father" -> R.string.auxilium_sections_our_father
        "hail-mary" -> R.string.auxilium_sections_hail_mary
        "glory-be" -> R.string.auxilium_sections_glory_be
        "precious-blood" -> R.string.auxilium_sections_precious_blood
        "conclusion" -> R.string.auxilium_sections_conclusion
        "invocations" -> R.string.auxilium_sections_invocations
        "sign-of-the-cross" -> R.string.auxilium_sections_sign_of_the_cross
        else -> null
    }?.let { text(it) }

    fun rate(rate: Double): String =
        NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 1 }.format(rate) + "×"

    /** "Third sorrowful mystery". */
    fun ordinal(mystery: Mystery): String {
        val ordinal = when (mystery.order) {
            1 -> R.string.ordinal_0
            2 -> R.string.ordinal_1
            3 -> R.string.ordinal_2
            4 -> R.string.ordinal_3
            else -> R.string.ordinal_4
        }
        val adjective = when (mystery.set) {
            MysterySet.JOYFUL -> R.string.set_adjective_joyful
            MysterySet.LUMINOUS -> R.string.set_adjective_luminous
            MysterySet.SORROWFUL -> R.string.set_adjective_sorrowful
            MysterySet.GLORIOUS -> R.string.set_adjective_glorious
        }
        return text(R.string.pray_mystery, text(ordinal), text(adjective))
    }

    /** Which prayer a step is, with the count for the Hail Marys. */
    fun heading(step: Step): String = when (val kind = step.kind) {
        is Step.Kind.Announce -> app.content.mystery(kind.mysteryId)?.let(::ordinal).orEmpty()
        is Step.Kind.Read -> text(R.string.pray_reading)
        is Step.Kind.Prayer -> {
            // Latin has no text of the Fatima prayer, but the heading is in the reader's language.
            val title = app.book(app.readingLocale(context)).prayer(kind.prayer)?.title ?: kind.prayer.id
            val whole = if (step.isForThePope) "${text(R.string.pray_for_the_pope)} · $title" else title
            step.count?.let { "$whole · ${text(R.string.pray_hail_mary_count, it.index, it.total)}" } ?: whole
        }
    }

    // region Dates

    /** [skeleton] lists the parts wanted, as `DateFormat.getBestDateTimePattern` takes them. */
    fun date(date: LocalDate, skeleton: String): String =
        DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale).format(date)

    fun day(date: LocalDate): String = date(date, "EEEEdMMMM")

    fun month(date: LocalDate): String = capitalized(date(date, "yMMMM"))

    fun weekday(date: LocalDate): String = date(date, "EEEE")

    fun weekdayInitial(date: LocalDate): String = date(date, "EEEEE")

    fun time(minutes: Int): String {
        val skeleton = if (DateFormat.is24HourFormat(context)) "Hmm" else "hmm"
        val pattern = DateFormat.getBestDateTimePattern(locale, skeleton)
        return DateTimeFormatter.ofPattern(pattern, locale).format(LocalTime.of(minutes / 60, minutes % 60))
    }

    /** Dates in Spanish start in lower case, also at the start of a line. */
    fun capitalized(text: String): String = text.replaceFirstChar { it.titlecase(locale) }

    // endregion
}
