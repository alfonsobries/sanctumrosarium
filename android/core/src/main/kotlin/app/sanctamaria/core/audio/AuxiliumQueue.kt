package app.sanctamaria.core.audio

import app.sanctamaria.core.content.Auxilium

/**
 * The day's prayers as the player plays them: one step per section, so the screen can follow
 * along and jump to a section. The Our Father, Hail Mary and Glory Be come from the Rosary's
 * own recordings. Null when any recording is missing.
 */
public fun buildAuxiliumQueue(
    sections: List<Auxilium.Section>,
    manifest: AudioManifest,
    rosary: AudioManifest,
    timing: QueueTiming,
): List<QueueStep>? = sections.map { section ->
    val parts = section.blocks.flatMapIndexed { index, block ->
        blockParts(block, "${section.id}.$index", manifest, rosary, timing) ?: return null
    }
    QueueStep("auxilium.${section.id}", parts)
}

private fun blockParts(
    block: Auxilium.Block,
    key: String,
    manifest: AudioManifest,
    rosary: AudioManifest,
    timing: QueueTiming,
): List<QueuePart>? {
    fun part(name: String, gap: Int) = manifest.tracks["$key.$name"]?.let { QueuePart(it, gap) }
    return when (block) {
        is Auxilium.Block.Prayer -> prayerParts(block.prayer.id, rosary, timing)
        is Auxilium.Block.Versicle -> listOf(
            part("call", timing.responseGapMs) ?: return null,
            part("response", timing.pauseMs) ?: return null,
        )
        is Auxilium.Block.Text ->
            if (block.response == null) {
                listOf(part("text", if (block.isLead) timing.responseGapMs else timing.pauseMs) ?: return null)
            } else {
                listOf(
                    part("text", timing.responseGapMs) ?: return null,
                    part("response", timing.pauseMs) ?: return null,
                )
            }
        is Auxilium.Block.Litany -> block.items.flatMapIndexed { line, item ->
            val gap = if (line == block.items.lastIndex) timing.pauseMs else 400
            if (item.response == null) {
                listOf(part("$line.call", gap) ?: return null)
            } else {
                listOf(part("$line.call", 250) ?: return null, part("$line.response", gap) ?: return null)
            }
        }
    }
}
