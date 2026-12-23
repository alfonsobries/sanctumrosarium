package app.sanctamaria.model

import android.content.Context
import android.net.Uri
import androidx.core.net.toUri
import app.sanctamaria.core.audio.AudioManifest
import app.sanctamaria.core.design.Artwork
import app.sanctamaria.core.engine.PrayerLocale
import java.io.IOException

/** Files shipped inside the app. */
object Media {
    fun path(artwork: Artwork): String = "mysteries/${artwork.file}"

    fun texture(name: String, dark: Boolean): String = "textures/$name-${if (dark) "dark" else "light"}.jpg"

    fun uri(path: String): Uri = "asset:///$path".toUri()

    /** A folder of recordings with its manifest. */
    class Pack private constructor(private val folder: String, val manifest: AudioManifest) {
        private val files = manifest.tracks.values.mapTo(HashSet()) { it.file }

        fun uri(file: String): Uri? = if (file in files) Media.uri("$folder/$file") else null

        companion object {
            fun rosary(context: Context, locale: PrayerLocale): Pack? = open(context, locale.id)

            fun scripture(context: Context, locale: PrayerLocale): Pack? =
                open(context, "scripture-${locale.scriptureLanguage}")

            fun auxilium(context: Context, locale: PrayerLocale): Pack? =
                open(context, "auxilium-${locale.scriptureLanguage}")

            private fun open(context: Context, name: String): Pack? = try {
                val text = context.assets.open("audio/$name/manifest.json").bufferedReader().use { it.readText() }
                Pack("audio/$name", AudioManifest.parse(text))
            } catch (_: IOException) {
                null
            }
        }
    }
}
