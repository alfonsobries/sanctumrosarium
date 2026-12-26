package app.sanctamaria.core.design

import app.sanctamaria.core.data.SkinId

/** The colours of a skin in one scheme, as 0xAARRGGBB, named by role. */
public data class Palette(
    val background: Long,
    val surface: Long,
    val surfaceRaised: Long,
    val foreground: Long,
    val muted: Long,
    val faint: Long,
    val border: Long,
    val accent: Long,
    val accentForeground: Long,
    val rubric: Long,
    val bead: Long,
    val beadDone: Long,
)

/** Names of the files in `shared/fonts`; a null [ui] is the system's own face. */
public data class SkinFonts(val display: String, val prayer: String, val prayerItalic: String, val ui: String?)

/**
 * @property artwork Null keeps the prayer to text alone.
 * @property texture A material behind the content.
 * @property radius Every rounded surface in the skin uses this one value.
 * @property dropCap Illuminated initial on the first word of each prayer.
 * @property textScale Every text in the app grows by this factor.
 */
public data class Skin(
    val id: SkinId,
    val fonts: SkinFonts,
    val artwork: ArtworkStyle?,
    val texture: String?,
    val radius: Int,
    val dropCap: Boolean,
    val textScale: Float,
    val light: Palette,
    val dark: Palette,
) {
    public companion object {
        private val byId = skinTable.associateBy { it.id }

        public fun of(id: SkinId): Skin = byId.getValue(id)
    }
}

/**
 * The image of a mystery.
 *
 * @property file Path inside the folder of mysteries.
 * @property color Its dominant colour, shown until it loads.
 * @property fillsFrame Square works fill their frame; any other shape is shown whole.
 */
public data class Artwork(
    val file: String,
    val color: Long,
    val title: String,
    val artist: String,
    val fillsFrame: Boolean,
) {
    public companion object {
        public fun of(mysteryId: String, style: ArtworkStyle): Artwork? = artworkTable[style]?.get(mysteryId)
    }
}
