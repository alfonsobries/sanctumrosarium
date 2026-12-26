package app.sanctamaria.ui

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

@Serializable
sealed interface Route : NavKey {
    /** The three tabs. */
    @Serializable data object Home : Route

    @Serializable data object Pray : Route

    @Serializable data object Lesson : Route

    @Serializable data object Promises : Route

    @Serializable data class Mystery(val id: String) : Route

    @Serializable data class Prayer(val id: String) : Route

    @Serializable data object Auxilium : Route

    /** @property page `settings` is the index. */
    @Serializable data class Settings(val page: String = "settings") : Route

    /** Only asked for from outside: a tab, by name. */
    @Serializable data class Tab(val name: String) : Route

    /** Only asked for from outside: the choices right before praying a set. */
    @Serializable data class Begin(val set: String) : Route
}
