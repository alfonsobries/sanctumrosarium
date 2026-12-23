package app.sanctamaria.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import app.sanctamaria.MainActivity
import app.sanctamaria.R
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.design.Artwork
import app.sanctamaria.core.design.Palette
import app.sanctamaria.core.design.Skin
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.mysterySetFor
import app.sanctamaria.model.Media
import app.sanctamaria.model.rosaryContent
import app.sanctamaria.model.stateStore
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withContext

private class Today(val title: String, val mysteries: List<String>, val skin: Skin, val image: Bitmap?)

/** Today's mysteries and the way in. Never what was prayed, nor how much. */
class TodayWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, WIDE, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val first = withContext(Dispatchers.IO) { read(context) }
        provideContent {
            // Glance keeps a drawn widget alive for a while and only recomposes it when updated.
            val update by updates.collectAsState()
            val today by produceState(first, update) { value = withContext(Dispatchers.IO) { read(context) } }
            Content(context, today)
        }
    }

    private fun read(context: Context): Today {
        val settings = try {
            stateStore(context).settings()
        } catch (error: Exception) {
            Log.e("TodayWidget", "Settings could not be read", error)
            Settings()
        }
        val set = mysterySetFor(LocalDate.now(), settings.luminous)
        val locale = when {
            context.getString(R.string.interface_language) == "en" -> PrayerLocale.ENGLISH
            settings.prayerLocale == PrayerLocale.SPAIN -> PrayerLocale.SPAIN
            else -> PrayerLocale.MEXICO
        }
        val mysteries = rosaryContent(context).mysteries(set)
        val skin = Skin.of(settings.skin)
        val image = skin.artwork?.let { Artwork.of(mysteries.first().id, it) }?.let { artwork ->
            // Everything a widget draws travels to the launcher in one message, which has a limit.
            val options = BitmapFactory.Options().apply {
                inSampleSize = 2
                inPreferredConfig = Bitmap.Config.RGB_565
            }
            context.assets.open(Media.path(artwork)).use { BitmapFactory.decodeStream(it, null, options) }
        }
        val title = when (set) {
            MysterySet.JOYFUL -> R.string.sets_joyful
            MysterySet.LUMINOUS -> R.string.sets_luminous
            MysterySet.SORROWFUL -> R.string.sets_sorrowful
            MysterySet.GLORIOUS -> R.string.sets_glorious
        }
        return Today(context.getString(title), mysteries.map { it.title(locale) }, skin, image)
    }

    companion object {
        /** Changes with each update asked for, so what is shown is read again. */
        val updates = MutableStateFlow(0)

        val SMALL = DpSize(110.dp, 110.dp)
        val WIDE = DpSize(230.dp, 110.dp)
        val LARGE = DpSize(230.dp, 260.dp)
    }
}

private fun Skin.color(role: (Palette) -> Long): ColorProvider = ColorProvider(Color(role(light)), Color(role(dark)))

@Composable
private fun Content(context: Context, today: Today) {
    val size = LocalSize.current
    val open = Intent(Intent.ACTION_VIEW, "sanctamaria://today".toUri(), context, MainActivity::class.java)
    val frame = GlanceModifier
        .fillMaxSize()
        .appWidgetBackground()
        .background(today.skin.color(Palette::background))
        .cornerRadius(24.dp)
        .clickable(actionStartActivity(open))
        .padding(14.dp)
    when {
        size.height >= TodayWidget.LARGE.height -> Column(frame) {
            Picture(today, GlanceModifier.fillMaxWidth().defaultWeight())
            Spacer(GlanceModifier.height(12.dp))
            Names(today, 22, 15)
        }
        size.width >= TodayWidget.WIDE.width -> Row(frame, verticalAlignment = Alignment.CenterVertically) {
            Picture(today, GlanceModifier.width(96.dp).fillMaxHeight())
            Spacer(GlanceModifier.width(14.dp))
            Names(today, 16, 12, GlanceModifier.defaultWeight())
        }
        else -> Column(frame) {
            Picture(today, GlanceModifier.fillMaxWidth().defaultWeight())
            Spacer(GlanceModifier.height(8.dp))
            Title(today, 15)
        }
    }
}

@Composable
private fun Picture(today: Today, modifier: GlanceModifier) {
    val image = today.image
    if (image == null) {
        Image(
            ImageProvider(R.drawable.ic_rosary),
            null,
            GlanceModifier.size(36.dp),
            colorFilter = ColorFilter.tint(today.skin.color(Palette::accent)),
        )
    } else {
        Image(ImageProvider(image), null, modifier.cornerRadius(minOf(today.skin.radius, 14).dp), ContentScale.Crop)
    }
}

@Composable
private fun Title(today: Today, size: Int) = Text(
    today.title,
    style = TextStyle(
        today.skin.color(Palette::foreground),
        size.sp,
        FontWeight.Bold,
        fontFamily = FontFamily.Serif,
    ),
    maxLines = 2,
)

@Composable
private fun Names(today: Today, title: Int, size: Int, modifier: GlanceModifier = GlanceModifier) {
    Column(modifier) {
        Title(today, title)
        Spacer(GlanceModifier.height(4.dp))
        today.mysteries.forEachIndexed { index, name ->
            Text("${index + 1}  $name", style = TextStyle(today.skin.color(Palette::muted), size.sp), maxLines = 1)
        }
    }
}

class TodayWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TodayWidget()

    /** Drawn now, and again when the day changes: another day, other mysteries. */
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        TodayWidget.updates.update { it + 1 }
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        val midnight = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
        context.getSystemService(AlarmManager::class.java)
            .setWindow(AlarmManager.RTC, midnight, SHORTEST_WINDOW, refresh(context))
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        context.getSystemService(AlarmManager::class.java).cancel(refresh(context))
    }

    companion object {
        /** Milliseconds. The system stretches any shorter one to this. */
        private const val SHORTEST_WINDOW = 10 * 60 * 1000L

        fun update(context: Context) {
            if (ids(context).isNotEmpty()) {
                context.sendBroadcast(intent(context))
            }
        }

        private fun ids(context: Context): IntArray = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, TodayWidgetReceiver::class.java))

        private fun intent(context: Context) = Intent(context, TodayWidgetReceiver::class.java)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids(context))

        private fun refresh(context: Context) = PendingIntent.getBroadcast(
            context,
            0,
            intent(context),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
