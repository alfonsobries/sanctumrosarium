package app.sanctamaria.core.content

import app.sanctamaria.core.engine.PrayerId
import java.time.LocalDate
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** The daily prayers of Auxilium Christianorum, a private devotion apart from the Rosary. */
public data class Auxilium(
    val links: Links,
    val source: ContentSource,
    private val sectionSources: Map<String, ContentSource>,
    val sections: List<Section>,
) {
    /** @property response Null for what everyone says, like the opening Kyrie. */
    @Serializable
    public data class Item(val call: String, val response: String? = null)

    public sealed interface Block {
        public data class Versicle(val call: String, val response: String) : Block

        /** @property isLead Marks a short spoken heading. [response] is what all answer after it. */
        public data class Text(val text: String, val isLead: Boolean, val response: String?) : Block

        public data class Litany(val items: List<Item>) : Block

        /** A prayer of the Rosary, taken from the prayers of the same language. */
        public data class Prayer(val prayer: PrayerId) : Block
    }

    /** @property day Said only on this weekday, 0 being Sunday. */
    public data class Section(val id: String, val day: Int?, val blocks: List<Block>)

    @Serializable
    public data class Links(val home: String, val requirements: String, val faq: String)

    /** The booklet, and where the texts it only names were taken from. */
    val sources: List<ContentSource> get() = listOf(source) + sectionSources.toSortedMap().values

    /** The prayers of one day in the order they are said: every day's, with that weekday's own. */
    public fun sectionsOn(date: LocalDate): List<Section> =
        sections.filter { it.day == null || it.day == date.dayOfWeek.value % 7 }

    @Serializable
    private class StoredBlock(
        val kind: String,
        val call: String? = null,
        val response: String? = null,
        val text: String? = null,
        val lead: Boolean = false,
        val items: List<Item> = emptyList(),
        val prayer: String? = null,
    ) {
        fun toBlock(): Block = when (kind) {
            "versicle" -> Block.Versicle(requireNotNull(call), requireNotNull(response))
            "text" -> Block.Text(requireNotNull(text), lead, response)
            "litany" -> Block.Litany(items)
            "prayer" -> Block.Prayer(PrayerId.entries.first { it.id == prayer })
            else -> error("Unknown block $kind")
        }
    }

    @Serializable
    private class StoredSection(val id: String, val day: Int? = null, val blocks: List<StoredBlock>)

    @Serializable
    private class Stored(
        val links: Links,
        val source: ContentSource,
        val sectionSources: Map<String, ContentSource>? = null,
        val sections: List<StoredSection>,
    )

    internal companion object {
        fun parse(json: Json, text: String): Auxilium {
            val stored = json.decodeFromString<Stored>(text)
            return Auxilium(
                links = stored.links,
                source = stored.source,
                sectionSources = stored.sectionSources.orEmpty(),
                sections = stored.sections.map { section ->
                    Section(section.id, section.day, section.blocks.map { it.toBlock() })
                },
            )
        }
    }
}
