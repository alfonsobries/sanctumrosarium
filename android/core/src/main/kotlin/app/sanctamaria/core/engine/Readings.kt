package app.sanctamaria.core.engine

import kotlin.math.abs

/** [evangelist] is the one always preferred; null takes turns. */
@JvmInline
public value class ReadingPreference(public val evangelist: Evangelist?) {
    public val id: String get() = evangelist?.id ?: "rotate"

    /**
     * Picks the passage to read for a mystery. When several Gospels tell it, each time it is
     * prayed the next one is read. A preferred evangelist wins whenever he tells the mystery.
     */
    public fun choose(readings: List<Reading>, timesPrayed: Int): Reading? {
        if (readings.isEmpty()) {
            return null
        }
        val preferred = evangelist?.let { wanted -> readings.find { it.evangelist == wanted } }
        return preferred ?: readings[abs(timesPrayed) % readings.size]
    }

    public companion object {
        public val Rotate: ReadingPreference = ReadingPreference(null)

        public fun of(id: String): ReadingPreference? =
            if (id == "rotate") Rotate else Evangelist.entries.find { it.id == id }?.let(::ReadingPreference)
    }
}
