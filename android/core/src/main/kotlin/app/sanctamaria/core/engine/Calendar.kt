package app.sanctamaria.core.engine

import java.time.DayOfWeek
import java.time.LocalDate

/**
 * RVM 38: Monday and Saturday joyful, Tuesday and Friday sorrowful, Wednesday and Sunday
 * glorious, Thursday luminous. Without the luminous mysteries, the order RVM 38 describes
 * as the earlier practice.
 */
public fun mysterySetFor(date: LocalDate, luminous: Boolean = true): MysterySet = when (date.dayOfWeek!!) {
    DayOfWeek.MONDAY -> MysterySet.JOYFUL
    DayOfWeek.TUESDAY, DayOfWeek.FRIDAY -> MysterySet.SORROWFUL
    DayOfWeek.WEDNESDAY, DayOfWeek.SUNDAY -> MysterySet.GLORIOUS
    DayOfWeek.THURSDAY -> if (luminous) MysterySet.LUMINOUS else MysterySet.JOYFUL
    DayOfWeek.SATURDAY -> if (luminous) MysterySet.JOYFUL else MysterySet.GLORIOUS
}
