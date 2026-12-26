package app.sanctamaria

import android.content.Intent
import android.util.Log
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.accessibility.enableAccessibilityChecks
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.tryPerformAccessibilityChecks
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityCheckResult.AccessibilityCheckResultType
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityCheckResultUtils.matchesCheck
import com.google.android.apps.common.testing.accessibility.framework.AccessibilityViewCheckResult
import com.google.android.apps.common.testing.accessibility.framework.checks.ImageContrastCheck
import com.google.android.apps.common.testing.accessibility.framework.checks.TextContrastCheck
import com.google.android.apps.common.testing.accessibility.framework.integrations.espresso.AccessibilityValidator
import org.hamcrest.CoreMatchers.anyOf
import org.hamcrest.Description
import org.hamcrest.TypeSafeMatcher
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** The system's own checks on every screen: contrast, touch targets and labels. */
class AccessibilityTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val found = mutableListOf<String>()

    @Before
    fun turnOn() = compose.enableAccessibilityChecks(
        // Contrast is only ever a warning, as it is read from the picture of the screen.
        AccessibilityValidator().setRunChecksFromRootView(true).setThrowExceptionFor(AccessibilityCheckResultType.WARNING)
            .setSuppressingResultMatcher(
                anyOf(
                    // Paintings: a dark work on a dark page is as the artist made it.
                    matchesCheck(ImageContrastCheck::class.java),
                    misreadUnderNeighbours,
                ),
            ),
    )

    /** The middle option of a segmented row counts as covered by its neighbours, and its colour is misread. */
    private val misreadUnderNeighbours = object : TypeSafeMatcher<AccessibilityViewCheckResult>() {
        override fun describeTo(description: Description) = Unit

        override fun matchesSafely(result: AccessibilityViewCheckResult): Boolean =
            result.accessibilityHierarchyCheck == TextContrastCheck::class.java &&
                result.metadata?.getBoolean(TextContrastCheck.KEY_IS_POTENTIALLY_OBSCURED, false) == true
    }

    private fun check(name: String, vararg state: Pair<String, String>, act: () -> Unit = {}) {
        val app = ApplicationProvider.getApplicationContext<RosaryApplication>()
        val intent = Intent(app, MainActivity::class.java)
        state.forEach { (key, value) -> intent.putExtra(key, value) }
        ActivityScenario.launch<MainActivity>(intent).use {
            compose.waitForIdle()
            act()
            // Images and fonts arrive after the first frame.
            Thread.sleep(700)
            try {
                compose.onAllNodes(isRoot()).onFirst().tryPerformAccessibilityChecks()
            } catch (error: Throwable) {
                found += "$name: ${error.message}"
                Log.e("AUDIT", "$name: ${error.message}")
            }
        }
    }

    private fun walk(appearance: String) {
        val look = "appearance" to appearance
        for (screen in listOf(
            "welcome", "today", "begin", "learn", "journal", "lesson", "promises", "mystery", "prayer",
            "settings", "voice", "rosary", "reminder", "devotion", "appearances", "auxilium",
        )) {
            check("$appearance $screen", "demo" to screen, "auxilium" to "true", look)
        }
        for (step in listOf("d1-announce", "d1-reading", "d1-hail-mary-2")) {
            check("$appearance $step", "demo" to "pray", "set" to "joyful", "step" to step, "guided" to "true", look)
        }
        check("$appearance finished", "demo" to "pray", "decade" to "1", "step" to "d1-glory-be", look) {
            val app = ApplicationProvider.getApplicationContext<RosaryApplication>()
            val next = compose.onAllNodesWithContentDescription(app.getString(R.string.pray_next))
            while (next.fetchSemanticsNodes().isNotEmpty()) {
                next.onFirst().performClick()
                compose.waitForIdle()
            }
            compose.onNodeWithText(app.getString(R.string.pray_done)).assertExists()
        }
        assertEquals("", found.joinToString("\n"))
    }

    @Test
    fun inLight() = walk("light")

    @Test
    fun inDark() = walk("dark")

    @Test
    fun inEveryStyle() {
        for (skin in listOf("silence", "mayores", "trazo", "manuscript", "glass", "maestros", "guadalupana", "kids")) {
            for (appearance in listOf("light", "dark")) {
                val look = arrayOf("skin" to skin, "appearance" to appearance)
                check("$skin $appearance pray", "demo" to "pray", "set" to "joyful", "step" to "d1-hail-mary-2", *look)
                check("$skin $appearance today", "demo" to "today", *look)
            }
        }
        assertEquals("", found.joinToString("\n"))
    }
}
