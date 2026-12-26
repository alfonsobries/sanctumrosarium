package app.sanctamaria.model

import android.content.Intent
import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import app.sanctamaria.RosaryApplication
import app.sanctamaria.core.data.Journal
import app.sanctamaria.core.data.JournalEntry
import app.sanctamaria.core.data.SavedSession
import app.sanctamaria.core.data.SessionPlan
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.StateStore
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.Scope
import app.sanctamaria.core.engine.mysterySetFor
import app.sanctamaria.ui.Route
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * Opens the app in one exact state, on data made for the occasion.
 *
 *     adb shell am start -S -n app.sanctamaria/.MainActivity \
 *       --es demo pray --es set sorrowful --es step d3-hail-mary-4 --es appearance dark
 *
 * `demo` is the screen: welcome, today, begin, learn, journal, pray, resume, lesson, auxilium,
 * promises, mystery, prayer, settings or one of its pages. The rest are settings by their
 * stored name, `now` for the clock, and `journal empty` for someone who has never prayed.
 */
fun demoModel(app: RosaryApplication, intent: Intent): AppModel? {
    val screen = intent.getStringExtra("demo") ?: return null
    val values = intent.extras?.keySet().orEmpty()
        .mapNotNull { key -> intent.getStringExtra(key)?.let { key to it } }.toMap()
    val settings = Settings.from(
        buildJsonObject {
            put("onboarded", JsonPrimitive(screen != "welcome"))
            put("mode", JsonPrimitive("tap"))
            for ((key, value) in values) {
                val typed = value.toBooleanStrictOrNull()?.let(::JsonPrimitive)
                    ?: value.toDoubleOrNull()?.let(::JsonPrimitive)
                    ?: JsonPrimitive(value)
                put(key, typed)
            }
        },
    )

    val directory = app.cacheDir.resolve("demo").also { it.deleteRecursively() }
    directory.mkdirs()
    val opened = Instant.now()
    val start = values["now"]?.let(Instant::parse) ?: opened
    val driver = BundledSQLiteDriver()
    val store = StateStore(directory, null, driver).also { it.save(settings) }
    val today = start.atZone(ZoneId.systemDefault()).toLocalDate()
    app.player.stop()
    val model = AppModel(
        app = app,
        content = rosaryContent(app),
        store = store,
        openJournal = {
            Journal(driver.open(directory.resolve("journal.db").path)).also { journal ->
                if (values["journal"] != "empty") {
                    demoEntries(today, settings.prayerLocale).forEach(journal::save)
                }
            }
        },
        remindersEnabled = false,
        now = { start.plus(Duration.between(opened, Instant.now())) },
    )
    if (screen == "pray" || screen == "resume") {
        val set = MysterySet.entries.find { it.id == values["set"] } ?: model.todaySet
        val mysteries = model.content.mysteries(set)
        val plan = SessionPlan.begin(
            set = set,
            scope = values["decade"]?.toIntOrNull()?.let(Scope::Decade) ?: Scope.Full,
            settings = settings,
            book = model.book(settings.prayerLocale),
            mysteries = mysteries,
            readingCounts = emptyMap(),
            now = model.now(),
        )
        val position = plan.steps(mysteries.map { it.id }).indexOfFirst { it.id == values["step"] }
        model.resume(SavedSession(plan, position.coerceAtLeast(0)))
    }
    model.requested = when (screen) {
        "pray" -> Route.Pray
        "learn", "journal" -> Route.Tab(screen)
        "begin" -> Route.Begin(model.todaySet.id)
        "lesson" -> Route.Lesson
        "auxilium" -> Route.Auxilium
        "promises" -> Route.Promises
        "mystery" -> Route.Mystery(values["id"] ?: "joyful-1-annunciation")
        "prayer" -> Route.Prayer(values["id"] ?: "hail-mary")
        "settings", "voice", "rosary", "reminder", "devotion", "appearances" -> Route.Settings(screen)
        else -> null
    }
    return model
}

/** A person who prays most days, some of them only a decade or two. */
private fun demoEntries(today: LocalDate, locale: PrayerLocale): List<JournalEntry> =
    (1L until 45L).filter { it % 7 != 3L && it % 11 != 5L }.map { back ->
        val day = today.minusDays(back)
        val decades = when {
            back % 9 == 4L -> 1
            back % 13 == 6L -> 3
            else -> 5
        }
        val start = day.atTime(LocalTime.of(20, 0)).atZone(ZoneId.systemDefault()).toInstant()
        JournalEntry(
            id = "demo-$back",
            kind = if (decades == 1) JournalEntry.Kind.DECADE else JournalEntry.Kind.ROSARY,
            mysterySet = mysterySetFor(day),
            locale = locale,
            prayedOn = day,
            startedAt = start,
            completedAt = if (decades == 3) null else start.plusSeconds(1200),
            decades = decades,
            durationSeconds = decades * 236,
            readings = null,
        )
    }
