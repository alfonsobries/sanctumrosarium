package app.sanctamaria.core.data

import androidx.sqlite.SQLiteConnection
import androidx.sqlite.SQLiteStatement
import androidx.sqlite.execSQL
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import java.time.Instant
import java.time.LocalDate
import kotlinx.serialization.json.Json

/**
 * One Rosary or one decade prayed, as the journal keeps it.
 *
 * @property readings Passage read for each mystery, by mystery id.
 */
public data class JournalEntry(
    val id: String,
    val kind: Kind,
    val mysterySet: MysterySet,
    val locale: PrayerLocale,
    val prayedOn: LocalDate,
    val startedAt: Instant,
    val completedAt: Instant?,
    val decades: Int,
    val durationSeconds: Int,
    val readings: Map<String, String>?,
) {
    public enum class Kind(public val id: String) { ROSARY("rosary"), DECADE("decade") }
}

public data class DaySummary(val prayedOn: LocalDate, val decades: Int, val sets: List<MysterySet>)

public data class JournalTotals(val rosaries: Int = 0, val decades: Int = 0, val days: Int = 0)

/**
 * The record of what was prayed. It lives only on this device; nothing leaves it.
 *
 * The file is the one every published version has written, in the same place and with the
 * same schema, so an update finds the journal where it was. Calls block: keep them off the
 * main thread.
 */
public class Journal(private val connection: SQLiteConnection, private val now: () -> Instant = Instant::now) {
    private val lock = Any()

    init {
        val version = query("PRAGMA user_version") { it.getLong(0).toInt() }.single()
        for (index in version until migrations.size) {
            connection.execSQL("BEGIN IMMEDIATE")
            try {
                migrations[index].forEach(connection::execSQL)
                connection.execSQL("PRAGMA user_version = ${index + 1}")
                connection.execSQL("COMMIT")
            } catch (error: Exception) {
                connection.execSQL("ROLLBACK")
                throw error
            }
        }
    }

    /**
     * Writes an entry, replacing an earlier state of the same session. What was prayed is never
     * taken away: a session that went back, or that knows less, only adds. One that was removed
     * stays removed, unless more was prayed of it since.
     */
    public fun save(entry: JournalEntry) {
        val earlier = find(entry.id) ?: return write(entry)
        val kept = entry.copy(completedAt = entry.completedAt ?: earlier.completedAt)
        write(
            if (earlier.decades <= entry.decades) {
                kept
            } else {
                kept.copy(
                    decades = earlier.decades,
                    durationSeconds = maxOf(entry.durationSeconds, earlier.durationSeconds),
                    readings = (earlier.readings.orEmpty() + entry.readings.orEmpty()).ifEmpty { null },
                )
            },
        )
    }

    private fun write(entry: JournalEntry) {
        query<Unit>(
            """
            INSERT OR REPLACE INTO prayers
              (id, kind, mystery_set, locale, prayed_on, started_at, completed_at, decades,
               duration_seconds, readings, client_updated_at, deleted_at, dirty)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 
              (SELECT deleted_at FROM prayers WHERE id = ? AND decades >= ?), 1)
            """,
            entry.id,
            entry.kind.id,
            entry.mysterySet.id,
            entry.locale.id,
            entry.prayedOn.toString(),
            Timestamp.format(entry.startedAt),
            entry.completedAt?.let(Timestamp::format),
            entry.decades,
            entry.durationSeconds,
            entry.readings?.let { Json.encodeToString(it) },
            Timestamp.format(now()),
            entry.id,
            entry.decades,
        )
    }

    /** Hides an entry without erasing it, so it can be brought back. */
    public fun remove(id: String) {
        val stamp = Timestamp.format(now())
        query<Unit>("UPDATE prayers SET deleted_at = ?, client_updated_at = ?, dirty = 1 WHERE id = ?", stamp, stamp, id)
    }

    public fun restore(id: String) {
        query<Unit>(
            "UPDATE prayers SET deleted_at = NULL, client_updated_at = ?, dirty = 1 WHERE id = ?",
            Timestamp.format(now()),
            id,
        )
    }

    public fun find(id: String): JournalEntry? =
        query("SELECT $COLUMNS FROM prayers WHERE id = ?", id, read = ::entry).firstOrNull()

    /** Entries prayed between two local dates, inclusive, newest first. */
    public fun entries(from: LocalDate, to: LocalDate): List<JournalEntry> = query(
        """
        SELECT $COLUMNS FROM prayers WHERE deleted_at IS NULL AND prayed_on BETWEEN ? AND ?
        ORDER BY started_at DESC
        """,
        from.toString(),
        to.toString(),
        read = ::entry,
    ).filterNotNull()

    public fun days(from: LocalDate, to: LocalDate): List<DaySummary> = entries(from, to)
        .groupBy { it.prayedOn }
        .map { (day, entries) -> DaySummary(day, entries.sumOf { it.decades }, entries.map { it.mysterySet }.distinct()) }
        .sortedBy { it.prayedOn }

    public fun totals(): JournalTotals = query(
        """
        SELECT
          COALESCE(SUM(CASE WHEN decades = 5 THEN 1 ELSE 0 END), 0),
          COALESCE(SUM(decades), 0),
          COUNT(DISTINCT prayed_on)
        FROM prayers WHERE deleted_at IS NULL AND decades > 0
        """,
    ) { JournalTotals(it.getLong(0).toInt(), it.getLong(1).toInt(), it.getLong(2).toInt()) }.single()

    /** How many times each mystery has had a reading, to rotate the Gospels. */
    public fun readingCounts(): Map<String, Int> =
        query("SELECT readings FROM prayers WHERE deleted_at IS NULL AND readings IS NOT NULL") {
            readings(it.getText(0))
        }.flatMap { it?.keys.orEmpty() }.groupingBy { it }.eachCount()

    private fun <T> query(sql: String, vararg values: Any?, read: ((SQLiteStatement) -> T)? = null): List<T> =
        synchronized(lock) {
            connection.prepare(sql.trimIndent()).use { statement ->
                values.forEachIndexed { offset, value ->
                    when (value) {
                        null -> statement.bindNull(offset + 1)
                        is Int -> statement.bindLong(offset + 1, value.toLong())
                        else -> statement.bindText(offset + 1, value.toString())
                    }
                }
                buildList {
                    while (statement.step()) {
                        if (read != null) {
                            add(read(statement))
                        }
                    }
                }
            }
        }

    private companion object {
        const val COLUMNS = "id, kind, mystery_set, locale, prayed_on, started_at, completed_at, " +
            "decades, duration_seconds, readings"

        /** Element `n` takes the schema from version `n` to `n + 1`. Never edit one that shipped. */
        val migrations = listOf(
            listOf(
                """
                CREATE TABLE prayers (
                  id TEXT PRIMARY KEY NOT NULL,
                  kind TEXT NOT NULL,
                  mystery_set TEXT NOT NULL,
                  locale TEXT NOT NULL,
                  prayed_on TEXT NOT NULL,
                  started_at TEXT NOT NULL,
                  completed_at TEXT,
                  decades INTEGER NOT NULL,
                  duration_seconds INTEGER NOT NULL,
                  readings TEXT,
                  client_updated_at TEXT NOT NULL,
                  deleted_at TEXT,
                  dirty INTEGER NOT NULL DEFAULT 1
                )
                """.trimIndent(),
                "CREATE INDEX prayers_prayed_on ON prayers (prayed_on)",
                "CREATE INDEX prayers_dirty ON prayers (dirty)",
            ),
        )

        fun readings(text: String): Map<String, String>? =
            runCatching { Json.decodeFromString<Map<String, String>>(text) }.getOrNull()

        /** Null for a row no version of the app could have written. */
        fun entry(row: SQLiteStatement): JournalEntry? = runCatching {
            JournalEntry(
                id = row.getText(0),
                kind = JournalEntry.Kind.entries.first { it.id == row.getText(1) },
                mysterySet = MysterySet.entries.first { it.id == row.getText(2) },
                locale = PrayerLocale.entries.first { it.id == row.getText(3) },
                prayedOn = LocalDate.parse(row.getText(4)),
                startedAt = Timestamp.parse(row.getText(5)),
                completedAt = if (row.isNull(6)) null else Timestamp.parse(row.getText(6)),
                decades = row.getLong(7).toInt(),
                durationSeconds = row.getLong(8).toInt(),
                readings = if (row.isNull(9)) null else readings(row.getText(9)),
            )
        }.getOrNull()
    }
}
