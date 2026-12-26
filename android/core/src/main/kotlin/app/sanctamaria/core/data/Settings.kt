package app.sanctamaria.core.data

import app.sanctamaria.core.engine.OpeningForm
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.ReadingPreference
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put

public enum class SkinId(public val id: String) {
    SILENCE("silence"),
    SIMPLE("simple"),
    MAYORES("mayores"),
    TRAZO("trazo"),
    MANUSCRIPT("manuscript"),
    GLASS("glass"),
    MAESTROS("maestros"),
    GUADALUPANA("guadalupana"),
    KIDS("kids"),
}

public enum class Appearance(public val id: String) { SYSTEM("system"), LIGHT("light"), DARK("dark") }

public enum class PrayMode(public val id: String) { LISTEN("listen"), TAP("tap") }

public enum class TextSize(public val id: String) { REGULAR("regular"), LARGE("large"), LARGER("larger") }

/**
 * @property prayerLocale Language the prayers are said in; independent of the interface's.
 * @property guided Short explanations before each part, for someone learning how to pray it.
 * @property pauseSeconds Silence after each prayer, to meditate.
 * @property openingForm Form of the opening Hail Marys; applied when the prayer locale has it.
 * @property luminous Off follows the week's order from before the luminous mysteries and
 *   hides them.
 * @property rosaryReminderAt Local time of the daily reminder, in minutes after midnight.
 * @property auxilium The Auxilium Christianorum prayers on Today, off until chosen.
 */
public data class Settings(
    val prayerLocale: PrayerLocale = PrayerLocale.MEXICO,
    val skin: SkinId = SkinId.SIMPLE,
    val appearance: Appearance = Appearance.SYSTEM,
    val mode: PrayMode = PrayMode.LISTEN,
    val guided: Boolean = false,
    val reading: Boolean = true,
    val gospel: ReadingPreference = ReadingPreference.Rotate,
    val pauseSeconds: Int = 1,
    val rate: Double = 1.0,
    val openingForm: OpeningForm = OpeningForm.STANDARD,
    val luminous: Boolean = true,
    val fatimaPrayer: Boolean = true,
    val prayerForThePope: Boolean = true,
    val litany: Boolean = false,
    val textSize: TextSize = TextSize.REGULAR,
    val rosaryReminder: Boolean = false,
    val rosaryReminderAt: Int = 20 * 60,
    val auxilium: Boolean = false,
    val auxiliumReminder: Boolean = false,
    val auxiliumReminderAt: Int = 12 * 60,
    val onboarded: Boolean = false,
) {
    public fun toJson(): JsonObject = buildJsonObject {
        put("prayerLocale", prayerLocale.id)
        put("skin", skin.id)
        put("appearance", appearance.id)
        put("mode", mode.id)
        put("guided", guided)
        put("reading", reading)
        put("gospel", gospel.id)
        put("pauseSeconds", pauseSeconds)
        put("rate", rate)
        put("openingForm", openingForm.id)
        put("luminous", luminous)
        put("fatimaPrayer", fatimaPrayer)
        put("prayerForThePope", prayerForThePope)
        put("litany", litany)
        put("textSize", textSize.id)
        put("rosaryReminder", rosaryReminder)
        put("rosaryReminderAt", rosaryReminderAt)
        put("auxilium", auxilium)
        put("auxiliumReminder", auxiliumReminder)
        put("auxiliumReminderAt", auxiliumReminderAt)
        put("onboarded", onboarded)
    }

    public companion object {
        /** Voice speeds offered; the player stretches time without changing pitch. */
        public val rates: List<Double> = listOf(0.8, 1.0, 1.2, 1.5, 2.0)

        /**
         * Each field stands alone: one that is missing or unreadable keeps its default and
         * the rest of the person's choices survive.
         */
        public fun from(stored: JsonElement?): Settings {
            val source = stored as? JsonObject ?: return Settings()
            val defaults = Settings()

            fun text(key: String) = (source[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
            fun number(key: String) = (source[key] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
            fun whole(key: String) = number(key)?.takeIf { it % 1.0 == 0.0 }?.toInt()
            fun minute(key: String) = whole(key)?.takeIf { it in 0 until 24 * 60 }
            fun flag(key: String, default: Boolean) =
                (source[key] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull ?: default

            return Settings(
                prayerLocale = PrayerLocale.entries.find { it.id == text("prayerLocale") } ?: defaults.prayerLocale,
                skin = SkinId.entries.find { it.id == text("skin") } ?: defaults.skin,
                appearance = Appearance.entries.find { it.id == text("appearance") } ?: defaults.appearance,
                mode = PrayMode.entries.find { it.id == text("mode") } ?: defaults.mode,
                guided = flag("guided", defaults.guided),
                reading = flag("reading", defaults.reading),
                gospel = text("gospel")?.let(ReadingPreference::of) ?: defaults.gospel,
                pauseSeconds = whole("pauseSeconds") ?: defaults.pauseSeconds,
                rate = number("rate") ?: defaults.rate,
                openingForm = OpeningForm.entries.find { it.id == text("openingForm") } ?: defaults.openingForm,
                luminous = flag("luminous", defaults.luminous),
                fatimaPrayer = flag("fatimaPrayer", defaults.fatimaPrayer),
                prayerForThePope = flag("prayerForThePope", defaults.prayerForThePope),
                litany = flag("litany", defaults.litany),
                textSize = TextSize.entries.find { it.id == text("textSize") } ?: defaults.textSize,
                rosaryReminder = flag("rosaryReminder", defaults.rosaryReminder),
                rosaryReminderAt = minute("rosaryReminderAt") ?: defaults.rosaryReminderAt,
                auxilium = flag("auxilium", defaults.auxilium),
                auxiliumReminder = flag("auxiliumReminder", defaults.auxiliumReminder),
                auxiliumReminderAt = minute("auxiliumReminderAt") ?: defaults.auxiliumReminderAt,
                onboarded = flag("onboarded", defaults.onboarded),
            )
        }
    }
}
