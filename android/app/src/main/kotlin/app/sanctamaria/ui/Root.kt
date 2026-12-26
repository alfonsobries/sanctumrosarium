package app.sanctamaria.ui

import android.app.UiModeManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.LocalActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.Crossfade
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.ui.NavDisplay
import app.sanctamaria.core.data.Appearance
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerId
import app.sanctamaria.core.engine.Scope
import app.sanctamaria.design.RosaryTheme
import app.sanctamaria.design.isDark
import app.sanctamaria.model.AppModel
import app.sanctamaria.model.Copy
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

val LocalModel = staticCompositionLocalOf<AppModel> { error("There is no model here") }
val LocalCopy = staticCompositionLocalOf<Copy> { error("There is no copy here") }

/** Moves between screens and begins prayers. */
class Navigator(private val model: AppModel, private val stack: NavBackStack<NavKey>, private val scope: CoroutineScope) {
    val isPraying: Boolean get() = stack.last() == Route.Pray

    fun open(route: Route) {
        if (stack.last() != route) {
            stack.add(route)
        }
    }

    fun back() {
        if (stack.size > 1) {
            stack.removeAt(stack.lastIndex)
        }
    }

    fun home() {
        while (stack.size > 1) {
            stack.removeAt(stack.lastIndex)
        }
    }

    fun begin(set: MysterySet) = pray { model.begin(set, Scope.Full) }

    fun beginDecade() = pray { model.beginDecade() }

    private fun pray(begin: suspend () -> Unit) {
        scope.launch {
            begin()
            home()
            open(Route.Pray)
        }
    }
}

@Composable
fun Root(model: AppModel) = key(model) {
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    val copy = remember(configuration) { Copy(context, model) }
    SystemAppearance(model.settings.appearance)
    LifecycleResumeEffect(model) {
        model.becomeActive()
        onPauseOrDispose {}
    }
    DayChanges(model)
    RosaryTheme(model.settings) {
        CompositionLocalProvider(LocalModel provides model, LocalCopy provides copy) { Screens() }
    }
}

/** Midnight, or another time zone, with the app in sight. */
@Composable
private fun DayChanges(model: AppModel) {
    val context = LocalContext.current
    DisposableEffect(context, model) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = model.refreshDay()
        }
        val changes = IntentFilter().apply {
            addAction(Intent.ACTION_DATE_CHANGED)
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        ContextCompat.registerReceiver(context, receiver, changes, ContextCompat.RECEIVER_NOT_EXPORTED)
        onDispose { context.unregisterReceiver(receiver) }
    }
}

@Composable
private fun Screens() {
    val model = LocalModel.current
    val stack = rememberNavBackStack(Route.Home)
    val scope = rememberCoroutineScope()
    val navigator = remember(stack) { Navigator(model, stack, scope) }
    var tab by rememberSaveable { mutableStateOf(HomeTab.PRAY) }
    var choosing: MysterySet? by rememberSaveable { mutableStateOf(null) }

    LaunchedEffect(model.requested, model.settings.onboarded) {
        val route = model.requested?.takeIf { model.settings.onboarded } ?: return@LaunchedEffect
        model.requested = null
        when (route) {
            is Route.Tab -> {
                // Its reminder says it is time to pray, and that is already happening.
                if (route.name == HomeTab.PRAY.id && navigator.isPraying) {
                    return@LaunchedEffect
                }
                navigator.home()
                tab = HomeTab.entries.find { it.id == route.name } ?: HomeTab.PRAY
            }
            is Route.Begin -> choosing = MysterySet.entries.find { it.id == route.set }
            Route.Pray -> if (model.prayer != null) navigator.open(route) else navigator.begin(model.todaySet)
            else -> {
                // The Rosary waits where it is: no voice goes on without its controls.
                model.prayer?.leave()
                navigator.home()
                navigator.open(route)
            }
        }
    }

    Crossfade(model.settings.onboarded, label = "onboarding") { isOnboarded ->
        if (!isOnboarded) {
            WelcomeScreen { learns ->
                model.update { copy(guided = learns, onboarded = true) }
                if (learns) {
                    navigator.open(Route.Lesson)
                }
            }
            return@Crossfade
        }
        NavDisplay(
            backStack = stack,
            onBack = navigator::back,
            entryProvider = entryProvider {
                entry<Route.Home> {
                    HomeScreen(navigator, tab, { tab = it }, choosing, { choosing = it })
                }
                entry<Route.Pray> { PrayScreen(navigator) }
                entry<Route.Lesson> { LessonScreen(navigator) }
                entry<Route.Promises> { PromisesScreen(navigator) }
                entry<Route.Mystery> { MysteryScreen(it.id, navigator) }
                entry<Route.Prayer> { route ->
                    PrayerScreen(PrayerId.entries.find { it.id == route.id } ?: PrayerId.HAIL_MARY, navigator)
                }
                entry<Route.Auxilium> { AuxiliumScreen(navigator) }
                entry<Route.Settings> { SettingsScreen(it.page, navigator) }
                entry<Route.Tab> {}
                entry<Route.Begin> {}
            },
        )
    }
}

/** The bars' icons follow the app's appearance, and so does the next launch screen. */
@Composable
private fun SystemAppearance(appearance: Appearance) {
    val activity = LocalActivity.current as? ComponentActivity ?: return
    val isDark = isDark(appearance)
    LaunchedEffect(isDark) {
        val clear = android.graphics.Color.TRANSPARENT
        val style = if (isDark) SystemBarStyle.dark(clear) else SystemBarStyle.light(clear, clear)
        activity.enableEdgeToEdge(style, style)
        if (Build.VERSION.SDK_INT >= 29) {
            activity.window.isNavigationBarContrastEnforced = false
        }
    }
    LaunchedEffect(appearance) {
        if (Build.VERSION.SDK_INT >= 31) {
            activity.getSystemService(UiModeManager::class.java).setApplicationNightMode(
                when (appearance) {
                    Appearance.SYSTEM -> UiModeManager.MODE_NIGHT_AUTO
                    Appearance.LIGHT -> UiModeManager.MODE_NIGHT_NO
                    Appearance.DARK -> UiModeManager.MODE_NIGHT_YES
                },
            )
        }
    }
}
