package app.sanctamaria.core

import app.sanctamaria.core.audio.AudioManifest
import app.sanctamaria.core.audio.QueueTiming
import app.sanctamaria.core.audio.buildAuxiliumQueue
import app.sanctamaria.core.audio.buildQueue
import app.sanctamaria.core.content.RosaryContent
import app.sanctamaria.core.data.SkinId
import app.sanctamaria.core.design.Skin
import app.sanctamaria.core.engine.Bead
import app.sanctamaria.core.engine.BeadState
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.OpeningForm
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.ReadingPreference
import app.sanctamaria.core.engine.RosaryOptions
import app.sanctamaria.core.engine.Scope
import app.sanctamaria.core.engine.SequenceSection
import app.sanctamaria.core.engine.Step
import app.sanctamaria.core.engine.beadsAt
import app.sanctamaria.core.engine.buildSequence
import app.sanctamaria.core.engine.coverMysteries
import app.sanctamaria.core.engine.decadeFills
import app.sanctamaria.core.engine.decadesCompleted
import app.sanctamaria.core.engine.guideNoteAt
import app.sanctamaria.core.engine.mysterySetFor
import app.sanctamaria.core.engine.nextDecadeStart
import app.sanctamaria.core.engine.previousDecadeStart
import app.sanctamaria.core.engine.sections
import java.io.File
import java.time.LocalDate
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** The cases `pnpm native:generate` exports from the TypeScript engine, which iOS passes too. */
class VectorTest {
    private val repository = File(System.getProperty("repository"))
    private val content = RosaryContent { repository.resolve("shared/content/$it").readText() }

    private inline fun <reified T> vectors(name: String): T =
        Json.decodeFromString(repository.resolve("shared/vectors/$name.json").readText())

    private fun manifest(name: String): AudioManifest =
        AudioManifest.parse(repository.resolve("app/assets/audio/$name/manifest.json").readText())

    private fun sequence(
        set: MysterySet,
        options: RosaryOptions,
        scope: Scope = Scope.Full,
        readings: Boolean = true,
    ): List<Step> {
        val mysteries = content.mysteries(set)
        val chosen = mysteries.associate { it.id to ReadingPreference.Rotate.choose(it.readings, 0)!! }
        return buildSequence(
            mysteries.map { it.id },
            scope,
            if (readings) options.copy(readings = chosen) else options,
        )
    }

    @Serializable
    data class Beads(val kind: String, val ourFather: String? = null, val prayed: Int, val current: Int?)

    @Serializable
    data class StepCase(
        val id: String,
        val kind: String,
        val section: String,
        val decade: Int?,
        val prayer: String?,
        val mystery: String?,
        val reading: String?,
        val count: String?,
        val intention: String?,
        val bead: String?,
        val cover: String?,
        val guide: String?,
        val beads: Beads,
        val decadesCompleted: Int,
        val nextDecade: Int?,
        val previousDecade: Int?,
    )

    private fun describe(steps: List<Step>): List<StepCase> {
        val covers = steps.coverMysteries()
        return steps.mapIndexed { index, step ->
            StepCase(
                id = step.id,
                kind = when (step.kind) {
                    is Step.Kind.Prayer -> "prayer"
                    is Step.Kind.Announce -> "announce"
                    is Step.Kind.Read -> "reading"
                },
                section = step.section.id,
                decade = step.decade,
                prayer = step.prayer?.id,
                mystery = step.mysteryId,
                reading = step.reading?.ref,
                count = step.count?.let { "${it.index}/${it.total}" },
                intention = if (step.isForThePope) "pope" else null,
                bead = when (val bead = step.bead) {
                    null -> null
                    Bead.Crucifix -> "crucifix"
                    Bead.OpeningLarge -> "opening-large"
                    is Bead.OpeningSmall -> "opening-small:${bead.index}"
                    Bead.Centerpiece -> "centerpiece"
                    is Bead.DecadeLarge -> "decade-large:${bead.decade}"
                    is Bead.DecadeSmall -> "decade-small:${bead.decade}:${bead.index}"
                },
                cover = covers[index],
                guide = steps.guideNoteAt(index)?.id,
                beads = when (val beads = steps.beadsAt(index)) {
                    is BeadState.Opening -> Beads("opening", null, beads.prayed, beads.current)
                    is BeadState.Decade -> Beads("decade", beads.ourFather.id, beads.prayed, beads.current)
                },
                decadesCompleted = steps.decadesCompleted(index),
                nextDecade = steps.nextDecadeStart(index),
                previousDecade = steps.previousDecadeStart(index),
            )
        }
    }

    @Serializable
    data class SectionCase(
        val kind: String,
        val decade: Int? = null,
        val mysteryId: String? = null,
        val prayer: String? = null,
        val start: Int,
        val end: Int,
    )

    private fun describe(section: SequenceSection): SectionCase {
        val base = SectionCase(kind = "", start = section.start, end = section.end)
        return when (val kind = section.kind) {
            SequenceSection.Kind.Opening -> base.copy(kind = "opening")
            SequenceSection.Kind.Pope -> base.copy(kind = "pope")
            is SequenceSection.Kind.Decade ->
                base.copy(kind = "decade", decade = kind.decade, mysteryId = kind.mysteryId)
            is SequenceSection.Kind.Closing -> base.copy(kind = "closing", prayer = kind.prayer.id)
        }
    }

    @Serializable
    class SequenceCase(
        val set: MysterySet,
        val openingForm: OpeningForm,
        val steps: List<StepCase>,
        val sections: List<SectionCase>,
        val finalFills: List<Double>,
        val middleFills: List<Double>,
    )

    @Test
    fun `every set prays the same steps`() {
        val cases = vectors<List<SequenceCase>>("sequences")
        assertEquals(8, cases.size)
        for (expected in cases) {
            val steps = sequence(expected.set, RosaryOptions(openingForm = expected.openingForm, litany = true))
            assertEquals(expected.steps, describe(steps))
            assertEquals(expected.sections, steps.sections().map(::describe))
            assertEquals(expected.finalFills, steps.decadeFills(steps.size))
            assertEquals(expected.middleFills, steps.decadeFills(steps.size / 2))
        }
    }

    @Serializable
    class FullCase(
        val openingForm: OpeningForm,
        val reading: Boolean,
        val fatimaPrayer: Boolean,
        val prayerForThePope: Boolean,
        val litany: Boolean,
        val ids: String,
    )

    @Serializable
    class DecadeCase(val set: MysterySet, val decade: Int, val steps: List<StepCase>)

    @Serializable
    class OptionCases(val full: List<FullCase>, val decades: List<DecadeCase>)

    @Test
    fun `every option and decade`() {
        val cases = vectors<OptionCases>("sequence-options")
        assertEquals(32, cases.full.size)
        assertEquals(20, cases.decades.size)
        for (expected in cases.full) {
            val options = RosaryOptions(
                openingForm = expected.openingForm,
                fatimaPrayer = expected.fatimaPrayer,
                prayerForThePope = expected.prayerForThePope,
                litany = expected.litany,
            )
            val steps = sequence(MysterySet.SORROWFUL, options, readings = expected.reading)
            assertEquals(expected.ids, steps.joinToString(" ") { it.id })
        }
        for (expected in cases.decades) {
            val steps = sequence(expected.set, RosaryOptions(litany = true), Scope.Decade(expected.decade))
            assertEquals(expected.steps, describe(steps))
        }
    }

    @Test
    fun `every day has its mysteries`() {
        val days = vectors<List<String>>("calendar")
        assertTrue(days.size > 1400)
        for (line in days) {
            val (day, set, withoutLuminous) = line.split(" ")
            val date = LocalDate.parse(day)
            assertEquals(set, mysterySetFor(date).id, day)
            assertEquals(withoutLuminous, mysterySetFor(date, luminous = false).id, day)
        }
    }

    @Serializable
    class ReadingCase(val mystery: String, val preference: String, val byTimesPrayed: List<String?>)

    @Test
    fun `gospels rotate`() {
        val cases = vectors<List<ReadingCase>>("readings")
        assertEquals(100, cases.size)
        for (expected in cases) {
            val mystery = content.mysteries.single { it.id == expected.mystery }
            val preference = ReadingPreference.of(expected.preference)!!
            assertEquals(expected.byTimesPrayed, List(8) { preference.choose(mystery.readings, it)?.ref })
        }
    }

    @Serializable
    class QueueCase(
        val locale: PrayerLocale,
        val pauseSeconds: Int,
        val recordedReadings: Boolean,
        val steps: List<String>,
    )

    @Test
    fun `queues play the same recordings`() {
        val cases = vectors<List<QueueCase>>("queues")
        assertEquals(24, cases.size)
        for (expected in cases) {
            val book = content.prayers(expected.locale)
            val passages = content.passages(expected.locale)
            val scripture = manifest("scripture-${expected.locale.scriptureLanguage}").tracks
            val options = RosaryOptions(fatimaPrayer = book.prayer(PrayerId.FATIMA_PRAYER) != null, litany = true)
            val queue = buildQueue(
                sequence(MysterySet.GLORIOUS, options),
                manifest(expected.locale.id),
                QueueTiming(pauseMs = expected.pauseSeconds * 1000),
                if (expected.recordedReadings) scripture else emptyMap(),
            ) { passages.getValue(it).silenceMs }
            val actual = queue!!.map { step ->
                "${step.id} " + step.parts.joinToString(" ") { "${it.file ?: "-"}+${it.gapAfterMs}/${it.durationMs}" }
            }
            assertEquals(expected.steps, actual)
        }
    }

    @Serializable
    private data class AuxiliumCase(val locale: PrayerLocale, val weekday: Int, val steps: List<String>)

    @Test
    fun `auxilium plays the same recordings`() {
        val cases = vectors<List<AuxiliumCase>>("auxilium")
        assertEquals(28, cases.size)
        val sunday = LocalDate.of(2026, 12, 20)
        for (case in cases) {
            val queue = buildAuxiliumQueue(
                content.auxilium(case.locale).sectionsOn(sunday.plusDays(case.weekday.toLong())),
                manifest("auxilium-${case.locale.scriptureLanguage}"),
                manifest(case.locale.id),
                QueueTiming(pauseMs = 3000),
            )
            val steps = queue?.map { step ->
                "${step.id} ${step.parts.joinToString(" ") { "${it.file}+${it.gapAfterMs}" }}"
            }
            assertEquals(case.steps, steps)
        }
    }

    @Test
    fun `reading material is complete`() {
        for (language in listOf("es", "en")) {
            val learn = content.learn(language)
            assertEquals(5, learn.howToPray.pages.size)
            assertEquals(15, learn.promises.promises.size)
            assertEquals(emptyList<Any>(), learn.promises.understanding.filter { it.sources.isEmpty() })
        }
        SkinId.entries.forEach { assertEquals(it, Skin.of(it).id) }
    }
}
