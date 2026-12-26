package app.sanctamaria.core.content

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
public data class Lesson(val title: String, val pages: List<Page>, val source: Source) {
    @Serializable
    public enum class Figure {
        @SerialName("cross") CROSS,
        @SerialName("opening") OPENING,
        @SerialName("decade") DECADE,
        @SerialName("sets") SETS,
    }

    /** A sentence quoted word for word, with the paragraph it comes from. */
    @Serializable
    public data class Quote(val text: String, val cite: String)

    @Serializable
    public data class Page(
        val title: String,
        val body: String,
        val quote: Quote? = null,
        val figure: Figure? = null,
    )

    @Serializable
    public data class Source(val title: String, val url: String)
}

/** The fifteen promises tradition attributes to Our Lady, framed as pious tradition. */
@Serializable
public data class Promises(val intro: String, val promises: List<Promise>, val understanding: List<Note>) {
    @Serializable
    public data class Promise(val n: Int, val text: String, val source: ContentSource)

    @Serializable
    public data class Note(val topic: String, val text: String, val sources: List<ContentSource>)

    /** Every source the promises are quoted from, once. */
    val sources: List<ContentSource> get() = promises.map { it.source }.distinctBy { it.url }
}

/** Reading material in the interface's language. */
@Serializable
public data class LearnContent(val howToPray: Lesson, val promises: Promises)
