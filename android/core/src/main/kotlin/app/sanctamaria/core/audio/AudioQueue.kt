package app.sanctamaria.core.audio

import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.Step
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
public data class AudioTrack(val file: String, val durationMs: Int)

/**
 * The recordings of one language, as `pnpm audio:generate` describes them.
 *
 * @property litanyResponses The track that answers each call of the litany, in order. Only
 *   the Rosary's packs have it.
 */
@Serializable
public data class AudioManifest(
    val tracks: Map<String, AudioTrack>,
    val litanyResponses: List<String>? = null,
) {
    public companion object {
        private val json = Json { ignoreUnknownKeys = true }

        public fun parse(text: String): AudioManifest = json.decodeFromString(text)
    }
}

/** @property file Null is silence. */
public data class QueuePart(val file: String?, val gapAfterMs: Int, val durationMs: Int) {
    internal constructor(track: AudioTrack, gapAfterMs: Int) : this(track.file, gapAfterMs, track.durationMs)
}

public data class QueueStep(val id: String, val parts: List<QueuePart>)

/**
 * @property pauseMs Silence after each prayer, chosen by the person.
 * @property responseGapMs Breath between the leader's half and the response.
 * @property afterAnnounceMs Silence after the mystery is announced (RVM 31).
 */
public data class QueueTiming(
    val pauseMs: Int,
    val responseGapMs: Int = 450,
    val afterAnnounceMs: Int = 4000,
)

/**
 * Turns the steps of a session into what the player plays: one entry per step, so the
 * player and the screen always share the same index. A passage without a recording becomes
 * silence long enough to read it. Null when a recording is missing.
 */
public fun buildQueue(
    steps: List<Step>,
    manifest: AudioManifest,
    timing: QueueTiming,
    scripture: Map<String, AudioTrack>,
    silenceFor: (String) -> Int,
): List<QueueStep>? = steps.map { step ->
    val parts = when (val kind = step.kind) {
        is Step.Kind.Announce -> manifest.tracks["announce.${kind.mysteryId}"]?.let {
            listOf(QueuePart(it, maxOf(timing.afterAnnounceMs, timing.pauseMs)))
        }
        is Step.Kind.Read -> {
            val track = scripture[kind.reading.ref]
            listOf(
                if (track != null) {
                    QueuePart(track, maxOf(timing.pauseMs, 1500))
                } else {
                    QueuePart(file = null, gapAfterMs = silenceFor(kind.reading.ref), durationMs = 0)
                },
            )
        }
        is Step.Kind.Prayer ->
            if (kind.prayer == PrayerId.LITANY_OF_LORETO) {
                litanyParts(manifest, timing)
            } else {
                prayerParts(kind.prayer.id, manifest, timing)
            }
    }
    QueueStep(step.id, parts ?: return null)
}

internal fun prayerParts(id: String, manifest: AudioManifest, timing: QueueTiming): List<QueuePart>? {
    val leader = manifest.tracks["$id.leader"] ?: return null
    val response = manifest.tracks["$id.response"] ?: return listOf(QueuePart(leader, timing.pauseMs))
    return listOf(QueuePart(leader, timing.responseGapMs), QueuePart(response, timing.pauseMs))
}

private fun litanyParts(manifest: AudioManifest, timing: QueueTiming): List<QueuePart>? {
    val responses = manifest.litanyResponses ?: return null
    return responses.flatMapIndexed { index, key ->
        val call = manifest.tracks["litany.$index.call"] ?: return null
        val response = manifest.tracks[key] ?: return null
        val isLast = index == responses.lastIndex
        listOf(QueuePart(call, 250), QueuePart(response, if (isLast) timing.pauseMs else 400))
    }
}
