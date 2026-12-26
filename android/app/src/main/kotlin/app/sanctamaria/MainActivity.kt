package app.sanctamaria

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import app.sanctamaria.model.AppModel
import app.sanctamaria.model.demoModel
import app.sanctamaria.ui.Root
import app.sanctamaria.ui.Route

class MainActivity : ComponentActivity() {
    private var model: AppModel? by mutableStateOf(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        open(intent, isNew = savedInstanceState == null)
        setContent { model?.let { Root(it) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        open(intent, isNew = true)
    }

    private fun open(intent: Intent, isNew: Boolean) {
        val application = application as RosaryApplication
        if (isNew) {
            demoModel(application, intent)?.let { application.model = it }
        }
        val model = application.model
        this.model = model
        val link = intent.data?.takeIf { isNew && it.scheme == "sanctamaria" } ?: return
        model.requested = when (link.host) {
            "auxilium" -> Route.Auxilium
            "pray" -> Route.Pray
            else -> Route.Tab("pray")
        }
    }
}
