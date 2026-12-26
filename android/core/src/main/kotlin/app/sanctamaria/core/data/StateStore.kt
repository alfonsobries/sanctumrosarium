package app.sanctamaria.core.data

import androidx.sqlite.SQLiteDriver
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.decodeFromJsonElement

/** Where versions up to 1.x left their data, inside the app's files folder. */
public class LegacyFiles(files: File) {
    private val directory: File = files.resolve("SQLite")
    public val journal: File = directory.resolve("journal.db")
    public val storage: File = directory.resolve("ExpoSQLiteStorage")
}

/**
 * The settings and the Rosary in progress, each in its own small file.
 *
 * The first time, both come from the key-value database that versions up to 1.x kept. That
 * database is only read, never changed.
 */
public class StateStore(
    private val directory: File,
    private val legacy: LegacyFiles?,
    private val driver: SQLiteDriver,
) {
    private val json = Json { ignoreUnknownKeys = true }

    public fun settings(): Settings {
        stored("settings")?.let { return Settings.from(it) }
        return Settings.from(imported("settings")).also(::save)
    }

    public fun save(settings: Settings) {
        write("settings", settings.toJson().toString())
    }

    public fun session(): SavedSession? {
        if (file("session").exists()) {
            return session(stored("session"))
        }
        return session(imported("session")).also(::save)
    }

    /** Null records that nothing is in progress, so an old session is not imported again. */
    public fun save(session: SavedSession?) {
        write("session", if (session == null) "null" else json.encodeToString(session))
    }

    private fun session(element: JsonElement?): SavedSession? =
        element?.takeIf { it !is JsonNull }?.let { runCatching { json.decodeFromJsonElement<SavedSession>(it) }.getOrNull() }

    /**
     * Null when the earlier version never stored the key. Throws when the file is there but
     * cannot be read, which must not be taken for a new install.
     */
    private fun imported(key: String): JsonElement? {
        val storage = legacy?.storage?.takeIf { it.exists() } ?: return null
        val text = driver.open(storage.path).use { connection ->
            val hasTable = connection.prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'storage'")
                .use { it.step() }
            if (!hasTable) {
                return null
            }
            connection.prepare("SELECT value FROM storage WHERE key = ?").use { statement ->
                statement.bindText(1, key)
                if (statement.step() && !statement.isNull(0)) statement.getText(0) else return null
            }
        }
        return runCatching { (json.parseToJsonElement(text) as? JsonObject)?.get("state") }.getOrNull()
    }

    private fun file(name: String) = directory.resolve("$name.json")

    /**
     * Null when there is no file. Throws when there is one that cannot be read: taking it for
     * a missing one would end up replacing it.
     */
    private fun stored(name: String): JsonElement? =
        file(name).takeIf { it.exists() }?.let { json.parseToJsonElement(it.readText()) }

    private fun write(name: String, text: String) {
        directory.mkdirs()
        val draft = directory.resolve("$name.json.tmp")
        draft.writeText(text)
        Files.move(
            draft.toPath(),
            file(name).toPath(),
            StandardCopyOption.ATOMIC_MOVE,
            StandardCopyOption.REPLACE_EXISTING,
        )
    }
}
