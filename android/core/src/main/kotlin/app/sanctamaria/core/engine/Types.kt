package app.sanctamaria.core.engine

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
public enum class MysterySet(public val id: String) {
    @SerialName("joyful") JOYFUL("joyful"),
    @SerialName("luminous") LUMINOUS("luminous"),
    @SerialName("sorrowful") SORROWFUL("sorrowful"),
    @SerialName("glorious") GLORIOUS("glorious");

    public companion object {
        public fun offered(luminous: Boolean): List<MysterySet> = entries.filter { luminous || it != LUMINOUS }
    }
}

/** Language and region of what is prayed, independent of the interface's language. */
@Serializable
public enum class PrayerLocale(public val id: String, public val scriptureLanguage: String) {
    @SerialName("es-MX") MEXICO("es-MX", "es"),
    @SerialName("es-ES") SPAIN("es-ES", "es"),
    @SerialName("en-US") ENGLISH("en-US", "en"),
    @SerialName("la") LATIN("la", "la"),
}

public enum class Evangelist(public val id: String) {
    MATTHEW("matthew"),
    MARK("mark"),
    LUKE("luke"),
    JOHN("john"),
}

/** A scripture passage that tells a mystery. [book] is the canonical English book name. */
@Serializable
public data class Reading(val book: String, val ref: String) {
    val evangelist: Evangelist? get() = Evangelist.entries.find { it.id == book.lowercase() }
}

public enum class PrayerId(public val id: String) {
    SIGN_OF_THE_CROSS("sign-of-the-cross"),
    APOSTLES_CREED("apostles-creed"),
    OUR_FATHER("our-father"),
    HAIL_MARY("hail-mary"),
    GLORY_BE("glory-be"),
    FATIMA_PRAYER("fatima-prayer"),
    HAIL_HOLY_QUEEN("hail-holy-queen"),
    CLOSING_PRAYER("rosary-closing-prayer"),
    LITANY_OF_LORETO("litany-of-loreto"),
    HAIL_MARY_FAITH("hail-mary-faith"),
    HAIL_MARY_HOPE("hail-mary-hope"),
    HAIL_MARY_CHARITY("hail-mary-charity"),
    TRINITY_SALUTATION("trinity-salutation"),
}

/**
 * How the three Hail Marys before the first mystery are said. [THREE_VIRTUES] is the
 * Hispanic form that entrusts faith, hope and charity to Mary.
 */
@Serializable
public enum class OpeningForm(public val id: String) {
    @SerialName("standard") STANDARD("standard"),
    @SerialName("three-virtues") THREE_VIRTUES("three-virtues"),
}

/** Where on a physical rosary a step is prayed. */
public sealed interface Bead {
    public data object Crucifix : Bead
    public data object OpeningLarge : Bead
    public data class OpeningSmall(val index: Int) : Bead
    public data object Centerpiece : Bead
    public data class DecadeLarge(val decade: Int) : Bead
    public data class DecadeSmall(val decade: Int, val index: Int) : Bead
}

/** [id] is stable within one sequence, so a session can be resumed. */
public data class Step(
    val id: String,
    val kind: Kind,
    val section: Section,
    val decade: Int? = null,
    val count: Count? = null,
    val isForThePope: Boolean = false,
    val bead: Bead? = null,
) {
    public enum class Section(public val id: String) { OPENING("opening"), DECADE("decade"), CLOSING("closing") }

    public sealed interface Kind {
        public data class Prayer(val prayer: PrayerId) : Kind
        public data class Announce(val mysteryId: String) : Kind
        public data class Read(val mysteryId: String, val reading: Reading) : Kind
    }

    public data class Count(val index: Int, val total: Int)

    val prayer: PrayerId? get() = (kind as? Kind.Prayer)?.prayer

    val mysteryId: String?
        get() = when (kind) {
            is Kind.Prayer -> null
            is Kind.Announce -> kind.mysteryId
            is Kind.Read -> kind.mysteryId
        }

    val reading: Reading? get() = (kind as? Kind.Read)?.reading

    val isAnnouncement: Boolean get() = kind is Kind.Announce
}

public sealed interface Scope {
    public data object Full : Scope
    public data class Decade(val decade: Int) : Scope
}
