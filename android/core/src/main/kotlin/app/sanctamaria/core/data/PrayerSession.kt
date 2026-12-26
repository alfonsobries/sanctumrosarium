package app.sanctamaria.core.data

import app.sanctamaria.core.content.Mystery
import app.sanctamaria.core.content.PrayerBook
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.OpeningForm
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.Reading
import app.sanctamaria.core.engine.RosaryOptions
import app.sanctamaria.core.engine.Scope
import app.sanctamaria.core.engine.Step
import app.sanctamaria.core.engine.buildSequence
import app.sanctamaria.core.engine.decadeEnding
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.math.roundToInt
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/** Instants as every version has stored them: ISO 8601 in UTC, with milliseconds. They sort as text. */
public object Timestamp {
    private val formatter = DateTimeFormatter.ofPattern("uuuu-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

    public fun format(instant: Instant): String = formatter.format(instant)

    public fun parse(text: String): Instant = Instant.parse(text)
}

internal object InstantSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(Timestamp.format(value))
    override fun deserialize(decoder: Decoder): Instant = Timestamp.parse(decoder.decodeString())
}

internal object LocalDateSerializer : KSerializer<LocalDate> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("LocalDate", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: LocalDate) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder): LocalDate = LocalDate.parse(decoder.decodeString())
}

/** How a [Scope] is stored: the kind, and the decade when it is only one. */
@Serializable
internal data class StoredScope(val kind: String, val decade: Int? = null) {
    fun toScope(): Scope = if (kind == "decade") Scope.Decade(requireNotNull(decade)) else Scope.Full
}

/**
 * Everything needed to rebuild the same steps after the app restarts.
 *
 * @property readings Reading chosen per mystery when the session began; null when readings
 *   are off.
 * @property prayedOn Local calendar date the session belongs to.
 */
@Serializable
@ConsistentCopyVisibility
public data class SessionPlan internal constructor(
    val id: String,
    val set: MysterySet,
    @Serializable internal val scope: StoredScope,
    val locale: PrayerLocale,
    // Absent in plans saved before the opening had forms.
    val openingForm: OpeningForm = OpeningForm.STANDARD,
    val fatimaPrayer: Boolean,
    val litany: Boolean,
    val prayerForThePope: Boolean = true,
    val readings: Map<String, Reading>? = null,
    @Serializable(InstantSerializer::class) val startedAt: Instant,
    @Serializable(LocalDateSerializer::class) val prayedOn: LocalDate,
) {
    val prayedScope: Scope get() = scope.toScope()

    public fun steps(mysteryIds: List<String>): List<Step> = buildSequence(
        mysteryIds,
        prayedScope,
        RosaryOptions(
            openingForm = openingForm,
            readings = readings.orEmpty(),
            fatimaPrayer = fatimaPrayer,
            prayerForThePope = prayerForThePope,
            litany = litany,
        ),
    )

    public companion object {
        /** @param readingCounts times each mystery has had a reading, to turn the Gospels. */
        public fun begin(
            set: MysterySet,
            scope: Scope,
            settings: Settings,
            book: PrayerBook,
            mysteries: List<Mystery>,
            readingCounts: Map<String, Int>,
            now: Instant = Instant.now(),
            zone: ZoneId = ZoneId.systemDefault(),
            id: String = UUID.randomUUID().toString(),
        ): SessionPlan = SessionPlan(
            id = id,
            set = set,
            scope = when (scope) {
                Scope.Full -> StoredScope("full")
                is Scope.Decade -> StoredScope("decade", scope.decade)
            },
            locale = settings.prayerLocale,
            openingForm = book.openingForm(settings.openingForm),
            fatimaPrayer = settings.fatimaPrayer && book.prayer(PrayerId.FATIMA_PRAYER) != null,
            litany = settings.litany,
            prayerForThePope = settings.prayerForThePope,
            readings = if (settings.reading) {
                buildMap {
                    for (mystery in mysteries) {
                        settings.gospel.choose(mystery.readings, readingCounts[mystery.id] ?: 0)
                            ?.let { put(mystery.id, it) }
                    }
                }
            } else {
                null
            },
            startedAt = now.truncatedTo(ChronoUnit.MILLIS),
            prayedOn = now.atZone(zone).toLocalDate(),
        )
    }
}

/**
 * A Rosary being prayed, with how far it has got.
 *
 * @property activeSeconds Seconds spent with the prayer screen open, excluding time in the
 *   background.
 * @property prayedDecades Decades prayed to their end, not jumped over. Null until the first
 *   move, and in sessions from versions that did not keep it: then, every decade before the
 *   position.
 */
@Serializable
public data class SavedSession(
    val plan: SessionPlan,
    val position: Int = 0,
    val activeSeconds: Double = 0.0,
    val prayedDecades: Set<Int>? = null,
) {
    public fun decadesPrayed(steps: List<Step>): Set<Int> {
        val passed = if (position >= steps.lastIndex) steps.size else position
        return prayedDecades ?: (0 until passed).mapNotNullTo(LinkedHashSet()) { steps.decadeEnding(it) }
    }

    /**
     * Going on from the end of a decade completes it; jumping past one does not.
     *
     * @param turning every step between was gone through, as with quick swipes.
     */
    public fun movedTo(target: Int, steps: List<Step>, turning: Boolean = false): SavedSession {
        val passed = if (turning || target == position + 1) position until target else IntRange.EMPTY
        return copy(
            position = target.coerceAtMost(steps.lastIndex),
            prayedDecades = decadesPrayed(steps) + passed.mapNotNull { steps.decadeEnding(it) },
        )
    }

    /** What goes into the journal if the session ends here, or null if no decade was prayed. */
    public fun journalEntry(steps: List<Step>, now: Instant = Instant.now()): JournalEntry? {
        val isFinished = position >= steps.lastIndex
        val prayed = decadesPrayed(steps)
        if (prayed.isEmpty()) {
            return null
        }
        val current = steps.getOrNull(position)?.decade
        val heard = steps.take(position + 1).filter { it.decade == current || it.decade in prayed }
            .mapNotNull { it.kind as? Step.Kind.Read }
            .associate { it.mysteryId to it.reading.ref }
        return JournalEntry(
            id = plan.id,
            kind = if (plan.prayedScope == Scope.Full) JournalEntry.Kind.ROSARY else JournalEntry.Kind.DECADE,
            mysterySet = plan.set,
            locale = plan.locale,
            prayedOn = plan.prayedOn,
            startedAt = plan.startedAt,
            completedAt = now.truncatedTo(ChronoUnit.MILLIS).takeIf { isFinished },
            decades = prayed.size,
            durationSeconds = activeSeconds.roundToInt().coerceAtLeast(0),
            readings = heard.ifEmpty { null },
        )
    }
}
