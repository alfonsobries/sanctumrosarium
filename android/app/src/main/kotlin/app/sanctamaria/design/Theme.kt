package app.sanctamaria.design

import android.content.res.AssetManager
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.TextSize
import app.sanctamaria.core.design.Artwork
import app.sanctamaria.core.design.Palette
import app.sanctamaria.core.design.Skin

/** The skin in use, resolved for the current scheme. */
@Immutable
class Theme(val skin: Skin, val isDark: Boolean, val type: Type) {
    private val palette: Palette = if (isDark) skin.dark else skin.light

    val background = Color(palette.background)
    val surface = Color(palette.surface)
    val surfaceRaised = Color(palette.surfaceRaised)
    val foreground = Color(palette.foreground)
    val muted = Color(palette.muted)
    val faint = Color(palette.faint)
    val border = Color(palette.border)
    val accent = Color(palette.accent)
    val accentForeground = Color(palette.accentForeground)
    val rubric = Color(palette.rubric)
    val bead = Color(palette.bead)
    val beadDone = Color(palette.beadDone)

    val card: Shape = RoundedCornerShape(skin.radius.dp)

    fun artwork(mysteryId: String?): Artwork? =
        mysteryId?.let { id -> skin.artwork?.let { Artwork.of(id, it) } }
}

/** Every text style, in the skin's faces and at its scale. */
@Immutable
class Type(skin: Skin, private val assets: AssetManager) {
    private val scale = skin.textScale

    private fun face(name: String, weight: FontWeight = FontWeight.Normal, style: FontStyle = FontStyle.Normal) =
        Font("fonts/$name.ttf", assets, weight, style)

    private val displayFace = FontFamily(face(skin.fonts.display))
    private val prayerFace = FontFamily(face(skin.fonts.prayer), face(skin.fonts.prayerItalic, style = FontStyle.Italic))
    private val uiFace = skin.fonts.ui?.let { name ->
        val bold = bolder[name]
        FontFamily(listOfNotNull(face(name), bold?.let { face(it, FontWeight.SemiBold) }))
    } ?: FontFamily.Default

    private fun ui(size: Int, line: Int, weight: FontWeight = FontWeight.Normal) =
        TextStyle(fontFamily = uiFace, fontWeight = weight, fontSize = (size * scale).sp, lineHeight = (line * scale).sp)

    private fun face(family: FontFamily, size: Float, line: Float, style: FontStyle = FontStyle.Normal) = TextStyle(
        fontFamily = family,
        fontStyle = style,
        fontSize = (size * scale).sp,
        lineHeight = (line * scale).sp,
        lineBreak = LineBreak.Paragraph,
    )

    val display = face(displayFace, 34f, 40f)
    val title = face(displayFace, 26f, 32f)
    val headline = ui(17, 22, FontWeight.SemiBold)
    val body = ui(17, 24)
    val callout = ui(16, 21)
    val footnote = ui(14, 19)
    val caption = ui(12, 16)
    val eyebrow = ui(12, 16, FontWeight.SemiBold).copy(letterSpacing = 1.2.sp)

    /** A drawn letter in the display face, for illuminated initials and previews. */
    val displayFamily: FontFamily get() = displayFace
    val prayerFamily: FontFamily get() = prayerFace

    /** The words being prayed, at the size the person chose. */
    fun prayer(size: TextSize, delta: Int = 0, italic: Boolean = false): TextStyle {
        val (points, line) = when (size) {
            TextSize.REGULAR -> 22 to 32
            TextSize.LARGE -> 26 to 37
            TextSize.LARGER -> 31 to 43
        }
        val style = if (italic) FontStyle.Italic else FontStyle.Normal
        return face(prayerFace, points + delta.toFloat(), line + delta.toFloat(), style)
    }

    /** Prayers and scripture set as reading material. */
    fun scripture(size: Int, italic: Boolean = false): TextStyle =
        face(prayerFace, size.toFloat(), size * 1.46f, if (italic) FontStyle.Italic else FontStyle.Normal)

    val material: Typography = Typography(
        titleLarge = ui(20, 26, FontWeight.SemiBold),
        titleMedium = headline,
        bodyLarge = callout,
        bodyMedium = ui(15, 21),
        bodySmall = footnote,
        labelLarge = ui(15, 20, FontWeight.SemiBold),
        labelMedium = ui(12, 16, FontWeight.SemiBold),
        labelSmall = ui(11, 16, FontWeight.SemiBold),
    )

    private companion object {
        val bolder = mapOf(
            "AtkinsonHyperlegible-Regular" to "AtkinsonHyperlegible-Bold",
            "DMSans-Regular" to "DMSans-Bold",
            "DMSans-Medium" to "DMSans-Bold",
            "Nunito-SemiBold" to "Nunito-ExtraBold",
        )
    }
}

val LocalTheme = staticCompositionLocalOf<Theme> { error("There is no skin here") }

/** The skin's colours in Material's roles, so its controls belong to the app. */
private fun Theme.scheme(): ColorScheme {
    val tint = accent.copy(alpha = if (isDark) 0.24f else 0.16f).compositeOver(surface)
    val base = if (isDark) darkColorScheme() else lightColorScheme()
    return base.copy(
        primary = accent,
        onPrimary = accentForeground,
        primaryContainer = tint,
        onPrimaryContainer = foreground,
        secondary = accent,
        onSecondary = accentForeground,
        secondaryContainer = tint,
        onSecondaryContainer = foreground,
        tertiary = accent,
        onTertiary = accentForeground,
        tertiaryContainer = tint,
        onTertiaryContainer = foreground,
        background = background,
        onBackground = foreground,
        surface = background,
        onSurface = foreground,
        surfaceVariant = surface,
        onSurfaceVariant = muted,
        surfaceTint = accent,
        surfaceBright = surfaceRaised,
        surfaceDim = surface,
        surfaceContainerLowest = background,
        surfaceContainerLow = surface,
        surfaceContainer = surface,
        surfaceContainerHigh = surface,
        surfaceContainerHighest = surfaceRaised,
        inverseSurface = foreground,
        inverseOnSurface = background,
        inversePrimary = accent,
        error = rubric,
        onError = background,
        outline = faint,
        outlineVariant = border,
    )
}

@Composable
fun isDark(appearance: Appearance): Boolean = when (appearance) {
    Appearance.SYSTEM -> isSystemInDarkTheme()
    Appearance.LIGHT -> false
    Appearance.DARK -> true
}

@Composable
fun RosaryTheme(settings: Settings, content: @Composable () -> Unit) {
    val isDark = isDark(settings.appearance)
    val assets = LocalContext.current.assets
    val theme = remember(settings.skin, isDark) {
        val skin = Skin.of(settings.skin)
        Theme(skin, isDark, Type(skin, assets))
    }
    val scheme = remember(theme) { theme.scheme() }
    MaterialTheme(colorScheme = scheme, typography = theme.type.material) {
        CompositionLocalProvider(
            LocalTheme provides theme,
            LocalContentColor provides theme.foreground,
            content = content,
        )
    }
}
