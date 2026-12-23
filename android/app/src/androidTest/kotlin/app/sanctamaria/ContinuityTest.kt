package app.sanctamaria

import android.content.Context
import android.content.Intent
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.core.net.toUri
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.platform.app.InstrumentationRegistry
import app.sanctamaria.audio.Player
import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** What happens around the prayer: another devotion, a link, midnight, a screen made again. */
class ContinuityTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val app: RosaryApplication get() = ApplicationProvider.getApplicationContext()
    private var scenario: ActivityScenario<MainActivity>? = null
    private var activity: MainActivity? = null
    private var first: Intent? = null

    private fun open(vararg state: Pair<String, String>) {
        val intent = Intent(ApplicationProvider.getApplicationContext<Context>(), MainActivity::class.java)
        state.forEach { (key, value) -> intent.putExtra(key, value) }
        scenario = ActivityScenario.launch<MainActivity>(intent).onActivity { activity = it }
    }

    /** As the system delivers it to the activity that is already there. */
    private fun follow(link: String) {
        first = onMain { activity!!.intent }
        app.startActivity(
            Intent(Intent.ACTION_VIEW, "sanctamaria://$link".toUri(), app, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun text(id: Int) = app.getString(id)

    private fun awaitText(id: Int) = compose.waitUntil(10_000) {
        compose.onAllNodes(hasText(text(id))).fetchSemanticsNodes().isNotEmpty()
    }

    private fun <T> onMain(work: () -> T): T {
        var result: T? = null
        InstrumentationRegistry.getInstrumentation().runOnMainSync { result = work() }
        @Suppress("UNCHECKED_CAST")
        return result as T
    }

    @After
    fun close() {
        onMain {
            app.model.endPrayer()
            // The scenario knows its activity by the intent it began with.
            first?.let { activity!!.intent = it }
        }
        scenario?.close()
    }

    @Test
    fun aNewRosaryLeavesTheOldRecordAlone() {
        open("demo" to "resume", "step" to "d3-hail-mary-4", "journal" to "empty")
        awaitText(R.string.home_pray)
        compose.onNodeWithText(text(R.string.home_pray)).performClick()
        compose.waitUntil(10_000) { compose.onAllNodes(hasContentDescription(text(R.string.pray_next))).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithContentDescription(text(R.string.pray_close)).performClick()
        awaitText(R.string.tabs_journal)
        compose.onNodeWithText(text(R.string.tabs_journal)).performClick()
        awaitText(R.string.journal_nothing)
    }

    @Test
    fun aScreenMadeAgainStaysWhereTheVoiceIs() {
        open("demo" to "pray", "step" to "d1-hail-mary-2")
        compose.waitForIdle()
        val target = onMain { app.model.prayer!!.steps.indexOfFirst { it.id == "d4-hail-mary-3" } }
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.CREATED)
        onMain { app.model.prayer!!.goTo(target) }
        scenario!!.recreate()
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
        compose.waitForIdle()
        Thread.sleep(1000)
        compose.waitForIdle()
        assertEquals(target, onMain { app.model.prayer!!.position })
    }

    @Test
    fun quickSwipesPastTheGloryBeCountTheDecade() {
        open("demo" to "pray", "step" to "d1-hail-mary-9")
        compose.waitForIdle()
        val start = onMain { app.model.prayer!!.position }
        // Each swipe catches the page before it has settled.
        compose.mainClock.autoAdvance = false
        repeat(5) {
            compose.onNode(hasScrollToIndexAction()).performTouchInput { swipeLeft(durationMillis = 60) }
            compose.mainClock.advanceTimeBy(100)
        }
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        assertTrue(onMain { app.model.prayer!!.position } > start + 2)
        assertEquals(1, onMain { app.model.prayer!!.decades })
    }

    @Test
    fun theRosaryTakesTheVoiceFromAuxilium() {
        open("demo" to "auxilium", "auxilium" to "true", "mode" to "listen")
        awaitText(R.string.auxilium_listen)
        compose.onNodeWithText(text(R.string.auxilium_listen)).performClick()
        compose.waitUntil(10_000) { onMain { app.player.isPlaying } }
        follow("pray")
        compose.waitUntil(15_000) { onMain { app.model.prayer?.isListening == true && app.player.isPlaying } }
        // It does not fall silent once Auxilium's screen has gone.
        compose.waitUntil(30_000) { onMain { app.model.prayer!!.position > 0 } }
        assertTrue(onMain { app.player.isPlaying })
    }

    @Test
    fun auxiliumDoesNotLeaveTheRosarySoundingBehind() {
        open("demo" to "pray", "mode" to "listen", "auxilium" to "true", "step" to "d1-hail-mary-2")
        compose.waitUntil(10_000) { onMain { app.player.isPlaying } }
        follow("auxilium")
        awaitText(R.string.auxilium_listen)
        assertEquals(Player.Availability.UNAVAILABLE, onMain { app.player.availability })
    }

    @Test
    fun dismissingTheNotificationLeavesAPlayButtonThatWorks() {
        open("demo" to "pray", "mode" to "listen", "step" to "d1-hail-mary-2")
        compose.waitUntil(10_000) { onMain { app.player.isPlaying } }
        onMain { app.player.remote.stop() }
        compose.waitUntil(5_000) { onMain { !app.player.isPlaying } }
        onMain { app.model.prayer!!.advance() }
        compose.waitUntil(10_000) { onMain { app.player.isPlaying } }
    }

    @Test
    fun comingBackAfterMidnightShowsTheNewDay() {
        // The last seconds of a Tuesday, wherever this runs.
        val late = LocalDateTime.of(2026, 12, 22, 23, 59, 54).atZone(ZoneId.systemDefault()).toInstant()
        open("demo" to "today", "now" to late.toString())
        awaitText(R.string.sets_sorrowful)
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.STARTED)
        Thread.sleep(7_000)
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
        awaitText(R.string.sets_glorious)
    }

    @Test
    fun timeAwayWithoutTheVoiceIsNotPrayer() {
        open("demo" to "pray", "step" to "d1-hail-mary-2")
        compose.waitForIdle()
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.CREATED)
        val before = onMain { app.model.prayer!!.session.activeSeconds }
        Thread.sleep(4_000)
        scenario!!.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
        compose.waitForIdle()
        onMain { app.model.prayer!!.next() }
        val counted = onMain { app.model.prayer!!.session.activeSeconds } - before
        assertTrue("Counted $counted seconds", counted < 3)
    }
}
