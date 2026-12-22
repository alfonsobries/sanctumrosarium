package app.sanctamaria

import android.app.Application
import app.sanctamaria.audio.Player
import app.sanctamaria.model.AppModel
import app.sanctamaria.model.launch

class RosaryApplication : Application() {
    /** The one voice of the app. It outlives the screens, so playback goes on without them. */
    val player: Player by lazy { Player(this) }

    /** Development builds replace it to open on demo data. */
    var model: AppModel
        get() = current ?: AppModel.launch(this).also { current = it }
        set(value) {
            current = value
        }

    private var current: AppModel? = null
}
