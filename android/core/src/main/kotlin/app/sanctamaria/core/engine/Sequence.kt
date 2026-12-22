package app.sanctamaria.core.engine

/**
 * @property readings Reading of each mystery by id; a mystery left out has no reading step.
 * @property prayerForThePope Our Father and Hail Mary for the intentions of the Pope, which
 *   conclude the prayer (RVM 37).
 */
public data class RosaryOptions(
    val openingForm: OpeningForm = OpeningForm.STANDARD,
    val readings: Map<String, Reading> = emptyMap(),
    val fatimaPrayer: Boolean = true,
    val prayerForThePope: Boolean = true,
    val litany: Boolean = false,
)

/**
 * The ordered steps of one Rosary, or of one decade. The essential core - each mystery
 * announced, Our Father, ten Hail Marys and Glory Be - is always there; only the frame
 * around it is optional.
 *
 * @param mysteryIds the five mysteries of the set, in order.
 */
public fun buildSequence(mysteryIds: List<String>, scope: Scope, options: RosaryOptions): List<Step> {
    require(mysteryIds.size == 5) { "A set has five mysteries" }
    return buildList {
        add(prayer("sign-of-the-cross", PrayerId.SIGN_OF_THE_CROSS, Step.Section.OPENING, Bead.Crucifix))
        when (scope) {
            Scope.Full -> {
                addOpening(options.openingForm)
                mysteryIds.forEachIndexed { index, id -> addDecade(index + 1, id, options) }
                addClosing(options)
            }
            is Scope.Decade -> {
                val decade = scope.decade.coerceIn(1, 5)
                addDecade(decade, mysteryIds[decade - 1], options)
            }
        }
        add(prayer("closing-sign-of-the-cross", PrayerId.SIGN_OF_THE_CROSS, Step.Section.CLOSING, Bead.Crucifix))
    }
}

private fun prayer(id: String, prayer: PrayerId, section: Step.Section, bead: Bead? = null): Step =
    Step(id, Step.Kind.Prayer(prayer), section, bead = bead)

private fun MutableList<Step>.addOpening(form: OpeningForm) {
    val opening = Step.Section.OPENING
    val hailMarys = when (form) {
        OpeningForm.STANDARD -> List(3) { PrayerId.HAIL_MARY }
        OpeningForm.THREE_VIRTUES ->
            listOf(PrayerId.HAIL_MARY_FAITH, PrayerId.HAIL_MARY_HOPE, PrayerId.HAIL_MARY_CHARITY)
    }
    add(prayer("opening-creed", PrayerId.APOSTLES_CREED, opening, Bead.Crucifix))
    add(prayer("opening-our-father", PrayerId.OUR_FATHER, opening, Bead.OpeningLarge))
    hailMarys.forEachIndexed { offset, id ->
        val index = offset + 1
        add(
            prayer("opening-hail-mary-$index", id, opening, Bead.OpeningSmall(index))
                .copy(count = Step.Count(index, 3)),
        )
    }
    if (form == OpeningForm.THREE_VIRTUES) {
        add(prayer("opening-trinity-salutation", PrayerId.TRINITY_SALUTATION, opening))
    }
    add(prayer("opening-glory-be", PrayerId.GLORY_BE, opening))
}

private fun MutableList<Step>.addDecade(decade: Int, mysteryId: String, options: RosaryOptions) {
    val large = Bead.DecadeLarge(decade)
    fun step(id: String, kind: Step.Kind, bead: Bead?, count: Step.Count? = null) {
        add(Step("d$decade-$id", kind, Step.Section.DECADE, decade, count, bead = bead))
    }
    step("announce", Step.Kind.Announce(mysteryId), large)
    options.readings[mysteryId]?.let { step("reading", Step.Kind.Read(mysteryId, it), large) }
    step("our-father", Step.Kind.Prayer(PrayerId.OUR_FATHER), large)
    for (index in 1..10) {
        val bead = Bead.DecadeSmall(decade, index)
        step("hail-mary-$index", Step.Kind.Prayer(PrayerId.HAIL_MARY), bead, Step.Count(index, 10))
    }
    step("glory-be", Step.Kind.Prayer(PrayerId.GLORY_BE), null)
    if (options.fatimaPrayer) {
        step("fatima", Step.Kind.Prayer(PrayerId.FATIMA_PRAYER), null)
    }
}

private fun MutableList<Step>.addClosing(options: RosaryOptions) {
    val closing = Step.Section.CLOSING
    if (options.prayerForThePope) {
        for (id in listOf(PrayerId.OUR_FATHER, PrayerId.HAIL_MARY)) {
            add(prayer("closing-pope-${id.id}", id, closing, Bead.Centerpiece).copy(isForThePope = true))
        }
    }
    val prayers = listOfNotNull(
        PrayerId.HAIL_HOLY_QUEEN,
        PrayerId.LITANY_OF_LORETO.takeIf { options.litany },
        PrayerId.CLOSING_PRAYER,
    )
    prayers.forEach { add(prayer("closing-${it.id}", it, closing, Bead.Centerpiece)) }
}
