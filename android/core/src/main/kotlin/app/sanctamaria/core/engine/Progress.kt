package app.sanctamaria.core.engine

/** What the beads on screen show while one step is prayed. */
public sealed interface BeadState {
    public enum class OurFather(public val id: String) { PENDING("pending"), CURRENT("current"), DONE("done") }

    public data class Decade(val ourFather: OurFather, val prayed: Int, val current: Int?) : BeadState

    /** Positions: 0 the cross, 1 the Our Father bead, 2-4 the three Hail Marys. */
    public data class Opening(val prayed: Int, val current: Int?) : BeadState
}

/** A place in the Rosary someone can jump to, with the first and last step it covers. */
public data class SequenceSection(val kind: Kind, val start: Int, val end: Int) {
    public sealed interface Kind {
        public data object Opening : Kind
        public data class Decade(val decade: Int, val mysteryId: String) : Kind
        public data object Pope : Kind
        public data class Closing(val prayer: PrayerId) : Kind
    }
}

public enum class GuideNote(public val id: String) {
    SIGN_OF_THE_CROSS("signOfTheCross"),
    CREED("creed"),
    OPENING_OUR_FATHER("openingOurFather"),
    OPENING_HAIL_MARY("openingHailMary"),
    OPENING_VIRTUES("openingVirtues"),
    OPENING_GLORY("openingGlory"),
    ANNOUNCE("announce"),
    READING("reading"),
    OUR_FATHER("ourFather"),
    HAIL_MARY("hailMary"),
    GLORY("glory"),
    FATIMA("fatima"),
    HAIL_HOLY_QUEEN("hailHolyQueen"),
    LITANY("litany"),
    CLOSING_PRAYER("closingPrayer"),
    POPE("pope"),
}

/** Decades whose Glory Be has been passed when [position] is the current step. */
public fun List<Step>.decadesCompleted(position: Int): Int =
    take(position.coerceAtLeast(0)).count { it.prayer == PrayerId.GLORY_BE && it.section == Step.Section.DECADE }

public fun List<Step>.nextDecadeStart(position: Int): Int? =
    indices.firstOrNull { it > position && this[it].isAnnouncement }

/** First step of the decade containing [position], or of the previous one when already there. */
public fun List<Step>.previousDecadeStart(position: Int): Int? =
    indices.lastOrNull { it < position && this[it].isAnnouncement }

private val finishedDecade = BeadState.Decade(BeadState.OurFather.DONE, prayed = 10, current = null)

public fun List<Step>.beadsAt(position: Int): BeadState {
    val step = getOrNull(position) ?: return finishedDecade
    val bead = step.bead
    return when (step.section) {
        Step.Section.OPENING -> when {
            bead is Bead.OpeningLarge -> BeadState.Opening(prayed = 0, current = 1)
            bead is Bead.OpeningSmall -> BeadState.Opening(prayed = bead.index, current = bead.index + 1)
            step.prayer == PrayerId.GLORY_BE -> BeadState.Opening(prayed = 4, current = null)
            else -> BeadState.Opening(prayed = 0, current = 0)
        }
        Step.Section.CLOSING -> finishedDecade
        Step.Section.DECADE -> when {
            step.prayer == null -> BeadState.Decade(BeadState.OurFather.PENDING, prayed = 0, current = null)
            bead is Bead.DecadeLarge -> BeadState.Decade(BeadState.OurFather.CURRENT, prayed = 0, current = null)
            bead is Bead.DecadeSmall -> BeadState.Decade(BeadState.OurFather.DONE, bead.index - 1, bead.index)
            else -> finishedDecade
        }
    }
}

/** How far through each of the five decades the person is, from 0 to 1. */
public fun List<Step>.decadeFills(position: Int): List<Double> = (1..5).map { decade ->
    val steps = indices.filter { this[it].decade == decade }
    if (steps.isEmpty()) 0.0 else steps.count { it < position }.toDouble() / steps.size
}

/**
 * The mystery whose image is the cover for each step: its decade's, the first decade's
 * before it begins and the last one's after it ends.
 */
public fun List<Step>.coverMysteries(): List<String?> {
    val announced = filter { it.isAnnouncement }
    var begun = false
    return map { step ->
        if (step.decade != null) {
            begun = true
            announced.find { it.decade == step.decade }?.mysteryId
        } else {
            (if (begun) announced.lastOrNull() else announced.firstOrNull())?.mysteryId
        }
    }
}

/** The closing sign of the cross belongs to the section before it. */
public fun List<Step>.sections(): List<SequenceSection> {
    val sections = mutableListOf<SequenceSection>()
    forEachIndexed { index, step ->
        val prayer = step.prayer
        val kind = when (step.section) {
            Step.Section.OPENING -> SequenceSection.Kind.Opening
            Step.Section.DECADE -> SequenceSection.Kind.Decade(
                step.decade ?: 0,
                find { it.isAnnouncement && it.decade == step.decade }?.mysteryId.orEmpty(),
            )
            Step.Section.CLOSING -> when {
                step.isForThePope -> SequenceSection.Kind.Pope
                prayer != null -> SequenceSection.Kind.Closing(prayer)
                else -> return@forEachIndexed
            }
        }
        val isClosingCross = step.section == Step.Section.CLOSING && prayer == PrayerId.SIGN_OF_THE_CROSS
        val last = sections.lastOrNull()
        if (last != null && (last.kind == kind || isClosingCross)) {
            sections[sections.lastIndex] = last.copy(end = index)
        } else {
            sections += SequenceSection(kind, index, index)
        }
    }
    return sections
}

/** The explanation shown with a step in guided mode: only the first time each part appears. */
public fun List<Step>.guideNoteAt(position: Int): GuideNote? {
    val note = getOrNull(position)?.guideNote ?: return null
    return note.takeIf { take(position).none { it.guideNote == note } }
}

private val Step.guideNote: GuideNote?
    get() {
        val prayer = when (kind) {
            is Step.Kind.Announce -> return GuideNote.ANNOUNCE
            is Step.Kind.Read -> return GuideNote.READING
            is Step.Kind.Prayer -> kind.prayer
        }
        if (isForThePope) {
            return GuideNote.POPE.takeIf { prayer == PrayerId.OUR_FATHER }
        }
        val isOpening = section == Step.Section.OPENING
        return when (prayer) {
            PrayerId.SIGN_OF_THE_CROSS -> GuideNote.SIGN_OF_THE_CROSS.takeIf { section != Step.Section.CLOSING }
            PrayerId.APOSTLES_CREED -> GuideNote.CREED
            PrayerId.OUR_FATHER -> if (isOpening) GuideNote.OPENING_OUR_FATHER else GuideNote.OUR_FATHER
            PrayerId.HAIL_MARY ->
                (if (isOpening) GuideNote.OPENING_HAIL_MARY else GuideNote.HAIL_MARY).takeIf { count?.index == 1 }
            PrayerId.HAIL_MARY_FAITH -> GuideNote.OPENING_VIRTUES
            PrayerId.HAIL_MARY_HOPE, PrayerId.HAIL_MARY_CHARITY, PrayerId.TRINITY_SALUTATION -> null
            PrayerId.GLORY_BE -> if (isOpening) GuideNote.OPENING_GLORY else GuideNote.GLORY
            PrayerId.FATIMA_PRAYER -> GuideNote.FATIMA
            PrayerId.HAIL_HOLY_QUEEN -> GuideNote.HAIL_HOLY_QUEEN
            PrayerId.LITANY_OF_LORETO -> GuideNote.LITANY
            PrayerId.CLOSING_PRAYER -> GuideNote.CLOSING_PRAYER
        }
    }

/** The decade whose Glory Be is the step at [position]: going on from there completes it. */
public fun List<Step>.decadeEnding(position: Int): Int? =
    getOrNull(position)?.takeIf { it.prayer == PrayerId.GLORY_BE && it.section == Step.Section.DECADE }?.decade
