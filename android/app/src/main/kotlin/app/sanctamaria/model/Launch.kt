package app.sanctamaria.model

import android.content.Context
import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import app.sanctamaria.RosaryApplication
import app.sanctamaria.core.content.RosaryContent
import app.sanctamaria.core.data.Journal
import app.sanctamaria.core.data.LegacyFiles
import app.sanctamaria.core.data.StateStore

fun rosaryContent(context: Context) = RosaryContent { name ->
    context.assets.open("content/$name").bufferedReader().use { it.readText() }
}

fun stateStore(context: Context) =
    StateStore(context.filesDir.resolve("state"), LegacyFiles(context.filesDir), BundledSQLiteDriver())

/** The app on this device's own data. */
fun AppModel.Companion.launch(app: RosaryApplication): AppModel = AppModel(
    app = app,
    content = rosaryContent(app),
    store = stateStore(app),
    openJournal = {
        val file = LegacyFiles(app.filesDir).journal
        file.parentFile?.mkdirs()
        Journal(BundledSQLiteDriver().open(file.path))
    },
)
