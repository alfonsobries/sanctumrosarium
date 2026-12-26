package app.sanctamaria.design

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.core.graphics.scale
import app.sanctamaria.core.design.Artwork
import app.sanctamaria.model.Media
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Images decoded off the main thread near the size they are shown, kept while there is room. */
private object ImageStore {
    private val cache = object : LruCache<String, Bitmap>(48 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.allocationByteCount
    }

    fun known(path: String, pixels: Int): Bitmap? = cache.get("$pixels $path")

    suspend fun load(assets: AssetManager, path: String, pixels: Int): Bitmap? = known(path, pixels)
        ?: withContext(Dispatchers.IO) {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            assets.open(path).use { BitmapFactory.decodeStream(it, null, bounds) }
            val options = BitmapFactory.Options().apply {
                inSampleSize = 1
                while (minOf(bounds.outWidth, bounds.outHeight) / (inSampleSize * 2) >= pixels) {
                    inSampleSize *= 2
                }
            }
            assets.open(path).use { BitmapFactory.decodeStream(it, null, options) }
        }?.let { if (pixels <= BLURRED) it.reduced() else it }?.also { cache.put("$pixels $path", it) }
}

/** An image shipped with the app. It takes the room it is given and fades in when ready. */
@Composable
fun LocalImage(path: String, modifier: Modifier = Modifier, scale: ContentScale = ContentScale.Crop, blurred: Boolean = false) {
    val assets = LocalContext.current.assets
    BoxWithConstraints(modifier) {
        // Few pixels stretched smoothly are a blur every version of Android can draw.
        val pixels = if (blurred) BLURRED else minOf(constraints.maxWidth, constraints.maxHeight)
        val known = remember(path, pixels) { ImageStore.known(path, pixels) }
        var image: ImageBitmap? by remember(path, pixels) { mutableStateOf(known?.asImageBitmap()) }
        val opacity = remember(path) { Animatable(if (known == null) 0f else 1f) }
        LaunchedEffect(path, pixels) {
            if (image == null && pixels > 0) {
                val loaded = ImageStore.load(assets, path, pixels) ?: return@LaunchedEffect
                image = loaded.asImageBitmap()
                opacity.animateTo(1f, tween(200))
            }
        }
        val shown = image ?: return@BoxWithConstraints
        Canvas(Modifier.fillMaxSize()) {
            val source = androidx.compose.ui.geometry.Size(shown.width.toFloat(), shown.height.toFloat())
            val factor = scale.computeScaleFactor(source, size)
            val width = (source.width * factor.scaleX).roundToInt()
            val height = (source.height * factor.scaleY).roundToInt()
            clipRect {
                drawImage(
                    image = shown,
                    dstOffset = IntOffset((size.width.roundToInt() - width) / 2, (size.height.roundToInt() - height) / 2),
                    dstSize = IntSize(width, height),
                    alpha = opacity.value,
                    filterQuality = FilterQuality.High,
                )
            }
        }
    }
}

/** Pixels of a blurred copy. */
private const val BLURRED = 12

private fun Bitmap.reduced(): Bitmap {
    val factor = BLURRED.toFloat() / minOf(width, height)
    return scale((width * factor).roundToInt(), (height * factor).roundToInt())
}

/**
 * A square frame for a mystery's image. Square works fill it edge to edge; a work of any other
 * shape is shown whole, never cropped, over a soft blur of the same picture.
 */
@Composable
fun ArtworkFrame(artwork: Artwork, modifier: Modifier = Modifier) {
    val label = "${artwork.title}, ${artwork.artist}"
    Box(
        modifier
            .aspectRatio(1f)
            .clip(LocalTheme.current.card)
            .background(Color(artwork.color))
            .semantics {
                contentDescription = label
                role = Role.Image
            },
    ) {
        if (!artwork.fillsFrame) {
            LocalImage(Media.path(artwork), Modifier.fillMaxSize(), blurred = true)
        }
        val scale = if (artwork.fillsFrame) ContentScale.Crop else ContentScale.Fit
        LocalImage(Media.path(artwork), Modifier.fillMaxSize(), scale)
    }
}

/** Decoration: the mystery it belongs to is always written next to it. */
@Composable
fun ArtworkThumbnail(artwork: Artwork, modifier: Modifier = Modifier) {
    LocalImage(Media.path(artwork), modifier.background(Color(artwork.color)).clearAndSetSemantics {})
}

/** The page every screen sits on: the skin's colour, and its material when it has one. */
@Composable
fun Page(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val theme = LocalTheme.current
    Box(modifier.fillMaxSize().background(theme.background)) {
        theme.skin.texture?.let {
            LocalImage(Media.texture(it, theme.isDark), Modifier.fillMaxSize().clearAndSetSemantics {})
        }
        content()
    }
}
