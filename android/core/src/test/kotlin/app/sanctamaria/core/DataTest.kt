package app.sanctamaria.core

import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import androidx.sqlite.execSQL
import app.sanctamaria.core.content.RosaryContent
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.data.Journal
import app.sanctamaria.core.data.JournalEntry
import app.sanctamaria.core.data.JournalTotals
import app.sanctamaria.core.data.LegacyFiles
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.data.SavedSession
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.SkinId
import app.sanctamaria.core.data.StateStore
import app.sanctamaria.core.data.Timestamp
import app.sanctamaria.core.engine.Evangelist
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.ReadingPreference
import app.sanctamaria.core.engine.Scope
import java.io.File
import java.time.LocalDate
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class DataTest {
    @TempDir
    lateinit var root: File

    private val driver = BundledSQLiteDriver()
    private val repository = File(System.getProperty("repository"))
    private val content = RosaryContent { repository.resolve("shared/content/$it").readText() }

    private inline fun <reified T> vectors(name: String): T =
        Json.decodeFromString(repository.resolve("shared/vectors/$name.json").readText())

    /** A device as versions up to 1.x left it, rebuilt from what that code really wrote. */
    private inner class Device(vararg storage: Pair<String, String>) {
        private val files = root.resolve(System.nanoTime().toString())
        val legacy = LegacyFiles(files)
        val native = files.resolve("native")
        val store = StateStore(native, legacy, driver)

        init {
            legacy.storage.parentFile.mkdirs()
            driver.open(legacy.storage.path).use { connection ->
                connection.execSQL("CREATE TABLE storage (key TEXT PRIMARY KEY NOT NULL, value TEXT)")
                for ((key, value) in storage) {
                    connection.prepare("INSERT INTO storage VALUES (?, ?)").use {
                        it.bindText(1, key)
                        it.bindText(2, value)
                        it.step()
                    }
                }
            }
        }
    }

    @Serializable
    class SettingsCase(val stored: String, val expected: JsonElement)

    @Test
    fun `published settings survive the update`() {
        val cases = vectors<List<SettingsCase>>("settings")
        assertEquals(10, cases.size)
        for (expected in cases) {
            val settings = Device("settings" to expected.stored).store.settings()
            assertEquals(Settings.from(expected.expected), settings)
            assertEquals(expected.expected.numbers(), settings.toJson().numbers())
        }
    }

    /** 1 and 1.0 are the same setting, written by different languages. */
    private fun JsonElement.numbers(): Map<String, String> =
        Json.decodeFromString<Map<String, JsonElement>>(toString()).mapValues { it.value.toString().removeSuffix(".0") }

    @Test
    fun `an unknown choice keeps the rest`() {
        val stored = """{"state":{"skin":"future","prayerLocale":"fr","gospel":"peter","litany":true},"version":1}"""
        val settings = Device("settings" to stored).store.settings()
        assertEquals(Settings(litany = true), settings)
        assertEquals(SkinId.SIMPLE, settings.skin)
    }

    @Test
    fun `later changes win over the old file`() {
        val store = Device("settings" to """{"state":{"litany":true},"version":1}""").store
        val changed = store.settings().copy(litany = false, gospel = ReadingPreference(Evangelist.JOHN))
        store.save(changed)
        assertEquals(changed, store.settings())
    }

    @Test
    fun `a new install starts with the defaults`() {
        val store = StateStore(root.resolve("native"), LegacyFiles(root.resolve("nothing")), driver)
        assertEquals(Settings(), store.settings())
        assertNull(store.session())
    }

    @Test
    fun `an unreadable old file is not a new install`() {
        val device = Device()
        device.legacy.storage.writeText("not a database, long enough to have a header".repeat(40))
        assertThrows(Exception::class.java) { device.store.settings() }
        assertFalse(device.native.resolve("settings.json").exists())
    }

    @Test
    fun `a damaged file is never replaced by reading it`() {
        val damaged = "{\"skin\":\"gla"
        for (device in listOf(Device(), Device("settings" to """{"state":{"litany":true},"version":1}"""))) {
            device.native.mkdirs()
            for (name in listOf("settings.json", "session.json")) {
                device.native.resolve(name).writeText(damaged)
            }
            assertThrows(Exception::class.java) { device.store.settings() }
            assertThrows(Exception::class.java) { device.store.session() }
            assertEquals(damaged, device.native.resolve("settings.json").readText())
            assertEquals(damaged, device.native.resolve("session.json").readText())
        }
    }

    @Serializable
    data class EntryCase(
        val id: String,
        val kind: String,
        val mysterySet: String,
        val locale: String,
        val prayedOn: String,
        val startedAt: String,
        val completedAt: String?,
        val decades: Int,
        val durationSeconds: Int,
        val readings: Map<String, String>?,
        val clientUpdatedAt: String? = null,
        val deletedAt: String? = null,
    )

    private fun describe(entry: JournalEntry) = EntryCase(
        entry.id,
        entry.kind.id,
        entry.mysterySet.id,
        entry.locale.id,
        entry.prayedOn.toString(),
        Timestamp.format(entry.startedAt),
        entry.completedAt?.let(Timestamp::format),
        entry.decades,
        entry.durationSeconds,
        entry.readings,
    )

    @Serializable
    class SessionCase(val stored: String, val ids: String, val endedAt: String, val entry: EntryCase?)

    @Test
    fun `a half prayed rosary continues after the update`() {
        val cases = vectors<List<SessionCase>>("sessions")
        assertEquals(20, cases.size)
        for (expected in cases) {
            val store = Device("session" to expected.stored).store
            val session = store.session()!!
            val steps = session.plan.steps(content.mysteries(session.plan.set).map { it.id })
            assertEquals(expected.ids, steps.joinToString(" ") { it.id })
            assertEquals(
                expected.entry,
                session.journalEntry(steps, Timestamp.parse(expected.endedAt))?.let(::describe),
            )
            assertEquals(session, store.session())
        }
    }

    @Test
    fun `decades jumped over are not counted`() {
        val plan = vectors<List<SessionCase>>("sessions").map { Device("session" to it.stored).store.session()!!.plan }
            .first { it.prayedScope == Scope.Full }
        val steps = plan.steps(content.mysteries(plan.set).map { it.id })
        val (third, fourth) = listOf(3, 4).map { decade -> steps.indexOfFirst { it.isAnnouncement && it.decade == decade } }

        var session = SavedSession(plan).movedTo(third, steps)
        assertNull(session.journalEntry(steps))
        for (target in third + 1..fourth) {
            session = session.movedTo(target, steps)
        }
        assertEquals(setOf(3), session.decadesPrayed(steps))

        // Going back to look does not take away what was prayed.
        session = session.movedTo(0, steps).movedTo(steps.lastIndex, steps)
        assertEquals(1, session.journalEntry(steps)?.decades)
        assertEquals(session, Json.decodeFromString<SavedSession>(Json.encodeToString(session)))
    }

    @Serializable
    class Move(val to: Int, val turning: Boolean)

    @Serializable
    class MoveCase(
        val stored: String,
        val moves: List<Move>,
        val endedAt: String,
        val prayed: List<Int>,
        val entry: EntryCase?,
    )

    @Test
    fun `moves count the same decades everywhere`() {
        val cases = vectors<List<MoveCase>>("moves")
        assertEquals(7, cases.size)
        for (expected in cases) {
            val saved = Device("session" to expected.stored).store.session()!!
            val steps = saved.plan.steps(content.mysteries(saved.plan.set).map { it.id })
            val session = expected.moves.fold(saved) { at, move -> at.movedTo(move.to, steps, move.turning) }
            assertEquals(expected.prayed, session.decadesPrayed(steps).sorted())
            assertEquals(
                expected.entry,
                session.journalEntry(steps, Timestamp.parse(expected.endedAt))?.let(::describe),
            )
        }
    }

    @Test
    fun `a finished session is not imported again`() {
        val store = Device("session" to vectors<List<SessionCase>>("sessions")[1].stored).store
        assertNotNull(store.session())
        store.save(null as SavedSession?)
        assertNull(store.session())
    }

    @Serializable
    class Row(
        val id: String,
        val kind: String,
        val mystery_set: String,
        val locale: String,
        val prayed_on: String,
        val started_at: String,
        val completed_at: String?,
        val decades: Int,
        val duration_seconds: Int,
        val readings: String?,
        val client_updated_at: String,
        val deleted_at: String?,
        val dirty: Int,
    )

    @Serializable
    class Day(val prayedOn: String, val decades: Int, val sets: List<MysterySet>)

    @Serializable
    class Totals(val rosaries: Int, val decades: Int, val days: Int)

    @Serializable
    class JournalCase(
        val schema: List<String>,
        val rows: List<Row>,
        val october: List<EntryCase>,
        val days: List<Day>,
        val totals: Totals,
        val readingCounts: Map<String, Int>,
    )

    private fun check(expected: JournalCase, journal: Journal) {
        val from = LocalDate.parse("2026-10-01")
        val to = LocalDate.parse("2026-10-31")
        assertEquals(expected.october.map { it.copy(clientUpdatedAt = null) }, journal.entries(from, to).map(::describe))
        val days = journal.days(from, to)
        assertEquals(expected.days.map { it.prayedOn }, days.map { it.prayedOn.toString() })
        assertEquals(expected.days.map { it.decades }, days.map { it.decades })
        assertEquals(expected.days.map { it.sets }, days.map { it.sets })
        val totals = expected.totals
        assertEquals(JournalTotals(totals.rosaries, totals.decades, totals.days), journal.totals())
        assertEquals(expected.readingCounts, journal.readingCounts())
    }

    @Test
    fun `opens the journal of the published app`() {
        val expected = vectors<JournalCase>("journal")
        val file = Device().legacy.journal
        driver.open(file.path).use { connection ->
            expected.schema.forEach(connection::execSQL)
            connection.execSQL("PRAGMA user_version = 1")
            for (row in expected.rows) {
                connection.prepare("INSERT INTO prayers VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)").use { insert ->
                    listOf(
                        row.id, row.kind, row.mystery_set, row.locale, row.prayed_on, row.started_at, row.completed_at,
                        row.decades, row.duration_seconds, row.readings, row.client_updated_at, row.deleted_at, row.dirty,
                    ).forEachIndexed { index, value ->
                        when (value) {
                            null -> insert.bindNull(index + 1)
                            is Int -> insert.bindLong(index + 1, value.toLong())
                            else -> insert.bindText(index + 1, value.toString())
                        }
                    }
                    insert.step()
                }
            }
        }
        check(expected, Journal(driver.open(file.path)))
    }

    @Test
    fun `writes what the published app wrote`() {
        val expected = vectors<JournalCase>("journal")
        val file = Device().legacy.journal
        val journal = Journal(driver.open(file.path)) { Timestamp.parse("2026-10-20T05:14:02.400Z") }
        for (row in expected.rows) {
            journal.save(
                JournalEntry(
                    id = row.id,
                    kind = JournalEntry.Kind.entries.first { it.id == row.kind },
                    mysterySet = MysterySet.entries.first { it.id == row.mystery_set },
                    locale = PrayerLocale.entries.first { it.id == row.locale },
                    prayedOn = LocalDate.parse(row.prayed_on),
                    startedAt = Timestamp.parse(row.started_at),
                    completedAt = row.completed_at?.let(Timestamp::parse),
                    decades = row.decades,
                    durationSeconds = row.duration_seconds,
                    readings = row.readings?.let { Json.decodeFromString(it) },
                ),
            )
        }
        journal.remove("e")
        check(expected, journal)
        val stored = driver.open(file.path).use { connection ->
            val sql = "SELECT started_at, readings, client_updated_at, deleted_at FROM prayers ORDER BY id"
            connection.prepare(sql).use {
                buildList {
                    while (it.step()) {
                        add(List(4) { column -> if (it.isNull(column)) null else it.getText(column) })
                    }
                }
            }
        }
        assertEquals(
            expected.rows.map { listOf(it.started_at, it.readings, it.client_updated_at, it.deleted_at) },
            stored,
        )
    }

    @Test
    fun `a removed entry can come back`() {
        val journal = Journal(driver.open(Device().legacy.journal.path))
        val instant = Timestamp.parse("2026-12-22T18:00:00.000Z")
        val entry = JournalEntry(
            "one", JournalEntry.Kind.ROSARY, MysterySet.JOYFUL, PrayerLocale.LATIN, LocalDate.parse("2026-12-22"),
            instant, instant, 5, 900, null,
        )
        journal.save(entry)
        journal.remove("one")
        assertEquals(JournalTotals(), journal.totals())
        journal.restore("one")
        assertEquals(1, journal.totals().rosaries)
        assertEquals(entry, journal.find("one"))

        // Saved again it stays removed; praying more of it brings it back.
        journal.save(entry.copy(id = "two", decades = 2))
        journal.remove("two")
        journal.save(entry.copy(id = "two", decades = 2))
        assertEquals(1, journal.entries(entry.prayedOn, entry.prayedOn).size)
        journal.save(entry.copy(id = "two", decades = 3))
        assertEquals(2, journal.entries(entry.prayedOn, entry.prayedOn).size)
    }

    /** The files a real installation of the published app wrote. */
    @Test
    fun `everything the published app kept is still there`() {
        val files = File(root, "published").also {
            repository.resolve("shared/fixtures/published-app").copyRecursively(it)
        }
        val legacy = LegacyFiles(files)
        val store = StateStore(files.resolve("state"), legacy, driver)

        val settings = store.settings()
        assertEquals(Appearance.DARK, settings.appearance)
        assertEquals(PrayMode.LISTEN, settings.mode)
        assertTrue(settings.onboarded)

        val session = requireNotNull(store.session())
        assertEquals(27, session.position)
        assertEquals(2, session.plan.steps(content.mysteries(session.plan.set).map { it.id })[27].decade)

        val day = LocalDate.of(2026, 12, 22)
        val entries = Journal(driver.open(legacy.journal.path)).entries(day, day)
        assertEquals(listOf("decade", "rosary"), entries.map { it.kind.id }.sorted())
        assertEquals(listOf(1, 1), entries.map { it.decades })
    }
}
