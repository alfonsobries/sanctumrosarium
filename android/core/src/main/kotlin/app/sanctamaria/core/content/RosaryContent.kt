package app.sanctamaria.core.content

import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.OpeningForm
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.Reading
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** @property primary The passage read when nothing else decides. */
@Serializable
public data class Mystery(
    val id: String,
    val set: MysterySet,
    val order: Int,
    private val titles: Map<String, String>,
    val readings: List<Reading>,
    val primary: String?,
) {
    public fun title(locale: PrayerLocale): String = titles[locale.id] ?: id
}

@Serializable
public data class ContentSource(val publisher: String, val title: String, val url: String)

/** @property responseFrom Index of the first line said by those responding, in community. */
@Serializable
public data class Prayer(
    val id: String,
    val category: Category,
    val title: String,
    val lines: List<String>,
    val responseFrom: Int?,
    val source: ContentSource,
) {
    @Serializable
    public enum class Category {
        @SerialName("magisterium") MAGISTERIUM,
        @SerialName("liturgy") LITURGY,
        @SerialName("pious-tradition") PIOUS_TRADITION,
    }
}

@Serializable
public data class CallAndResponse(val call: String, val response: String)

/** The prayers of one language, with every fallback already resolved by the generator. */
@Serializable
public data class PrayerBook(
    val locale: PrayerLocale,
    val openingForms: List<OpeningForm>,
    val litany: List<CallAndResponse>,
    val prayers: List<Prayer>,
) {
    public fun prayer(id: PrayerId): Prayer? = prayers.find { it.id == id.id }

    /** The chosen form when this language has a sourced text for it, else the standard one. */
    public fun openingForm(chosen: OpeningForm): OpeningForm =
        if (chosen in openingForms) chosen else OpeningForm.STANDARD
}

/** @property silenceMs Time left to read it in silence when it has no recording. */
@Serializable
public data class Passage(val displayRef: String, val text: String, val silenceMs: Int)

/**
 * What is prayed, read from the files `pnpm native:generate` writes in `shared/content`.
 *
 * @param read returns the text of a file by name; assets on a device, the folder in tests.
 */
public class RosaryContent(private val read: (String) -> String) {
    @Serializable
    private class SetTitles(val id: MysterySet, val titles: Map<String, String>)

    @Serializable
    private class MysteriesFile(val sets: List<SetTitles>, val mysteries: List<Mystery>)

    @Serializable
    private class PassagesFile(val passages: Map<String, Passage>)

    private val json = Json { ignoreUnknownKeys = true }
    private val file: MysteriesFile by lazy { json.decodeFromString(read("mysteries.json")) }

    public val mysteries: List<Mystery> get() = file.mysteries

    public fun mystery(id: String): Mystery? = mysteries.find { it.id == id }

    public fun mysteries(set: MysterySet): List<Mystery> = mysteries.filter { it.set == set }.sortedBy { it.order }

    public fun title(set: MysterySet, locale: PrayerLocale): String =
        file.sets.find { it.id == set }?.titles?.get(locale.id) ?: set.id

    public fun prayers(locale: PrayerLocale): PrayerBook = json.decodeFromString(read("prayers-${locale.id}.json"))

    public fun passages(locale: PrayerLocale): Map<String, Passage> =
        json.decodeFromString<PassagesFile>(read("passages-${locale.scriptureLanguage}.json")).passages

    /** @param language `es` or `en`. */
    public fun learn(language: String): LearnContent = json.decodeFromString(read("learn-$language.json"))

    public fun auxilium(locale: PrayerLocale): Auxilium = Auxilium.parse(json, read("auxilium-${locale.id}.json"))
}
