package app.sanctamaria.model

import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.sanctamaria.audio.PlayerPart
import app.sanctamaria.audio.PlayerStep
import app.sanctamaria.core.audio.QueueTiming
import app.sanctamaria.core.audio.buildQueue
import app.sanctamaria.core.data.PrayMode
import app.sanctamaria.core.data.SavedSession
import app.sanctamaria.core.data.SessionPlan
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.design.Artwork
import app.sanctamaria.core.design.ArtworkStyle
import app.sanctamaria.core.design.Skin
import app.sanctamaria.core.engine.Step
import app.sanctamaria.core.engine.coverMysteries
import app.sanctamaria.core.engine.sections
import java.time.Duration
import java.time.Instant

/** The Rosary being prayed: where it is, what sounds and what goes into the journal. */
class PrayerModel(saved: SavedSession, private val app: AppModel) {
    val steps: List<Step> = saved.plan.steps(app.content.mysteries(saved.plan.set).map { it.id })
    val sections = steps.sections()
    val book = app.book(saved.plan.locale)

    var session: SavedSession by mutableStateOf(saved.copy(position = saved.position.coerceIn(steps.indices)))
        private set
    var isFinished by mutableStateOf(false)
        private set

    private var savedDecades = -1
    private var countingSince: Instant? = null
    private var isOnScreen = false
    private var audioQueue: Any? = null

    val plan: SessionPlan get() = session.plan
    val position: Int get() = session.position
    val step: Step get() = steps[position]
    val isLast: Boolean get() = position == steps.lastIndex
    val decades: Int get() = session.decadesPrayed(steps).size

    /** The voice loaded is this Rosary's, not that of another devotion. */
    private val hasAudio: Boolean get() = app.player.queue.let { it != null && it === audioQueue }

    val isListening: Boolean get() = app.settings.mode == PrayMode.LISTEN && hasAudio

    /** Leaving now loses nothing worth asking about. */
    val hasBarelyBegun: Boolean get() = decades == 0 && position < 3

    fun mysteryId(step: Step): String? =
        step.decade?.let { decade -> steps.find { it.isAnnouncement && it.decade == decade }?.mysteryId }

    // region Moving

    /** Pages turned by hand: two quick swipes arrive as one move, with every step in between seen. */
    fun turnTo(target: Int) = goTo(target, turning = true)

    fun goTo(target: Int, turning: Boolean = false) {
        if (target !in steps.indices || target == position || isFinished) {
            return
        }
        moveTo(target, turning)
        if (isListening) {
            app.player.skipTo(target)
        }
    }

    fun next() = if (isLast) finish() else goTo(position + 1)

    fun previous() = goTo(position - 1)

    /** The main action: pause or go on listening, or move on when praying by hand. */
    fun advance() = if (isListening) app.player.toggle() else next()

    private fun moveTo(target: Int, turning: Boolean = false) {
        count()
        session = session.movedTo(target, steps, turning)
        app.save(session)
        recordProgress()
    }

    private fun finish() {
        if (isFinished) {
            return
        }
        count()
        session = session.movedTo(if (isLast) steps.size else steps.lastIndex, steps)
        isFinished = true
        recordProgress()
        app.player.stop()
        // In the journal already: nothing is left to resume.
        app.save(null as SavedSession?)
    }

    // endregion
    // region On screen

    fun appear() {
        // First what went before, by what it was: time away without the voice is not prayer.
        count()
        isOnScreen = true
        countingSince = countingSince ?: app.now()
        if (app.settings.mode == PrayMode.LISTEN && !hasAudio && !isFinished) {
            startAudio()
        }
    }

    fun disappear() {
        count()
        isOnScreen = false
        app.save(session.takeUnless { isFinished })
    }

    fun leave() {
        // Left over from an earlier launch and never opened in this one, there is nothing new
        // to write, and the entry may have been deleted since.
        if (countingSince != null) {
            count()
            countingSince = null
            recordProgress(force = true)
            app.save(session.takeUnless { isFinished })
        }
        app.player.stop()
    }

    fun settingsChanged(old: Settings) {
        val new = app.settings
        if (countingSince == null || isFinished) {
            return
        }
        when {
            new.mode != old.mode || new.pauseSeconds != old.pauseSeconds ->
                if (new.mode == PrayMode.LISTEN) startAudio() else app.player.stop()
            new.rate != old.rate -> app.player.setRate(new.rate)
        }
    }

    /** Time praying: with the prayer on screen, or with the voice going on while it is not. */
    private fun count() {
        val since = countingSince ?: return
        val now = app.now()
        if (isOnScreen || app.player.isPlaying) {
            val seconds = Duration.between(since, now).toMillis() / 1000.0
            session = session.copy(activeSeconds = session.activeSeconds + seconds.coerceAtLeast(0.0))
        }
        countingSince = now
    }

    /** Written each time a decade ends, so leaving at any moment never loses what was prayed. */
    private fun recordProgress(force: Boolean = false) {
        if (!force && decades == savedDecades) {
            return
        }
        savedDecades = decades
        session.journalEntry(steps, app.now())?.let(app::record)
    }

    // endregion

    private fun startAudio() {
        val context = app.app
        val locale = plan.locale
        val pack = Media.Pack.rosary(context, locale)
        val scripture = Media.Pack.scripture(context, locale)
        if (pack == null || scripture == null) {
            Log.e(AppModel.TAG, "Recordings are missing for ${locale.id}")
        }
        val queue = pack?.let {
            buildQueue(
                steps = steps,
                manifest = it.manifest,
                timing = QueueTiming(pauseMs = app.settings.pauseSeconds * 1000),
                scripture = scripture?.manifest?.tracks.orEmpty(),
                silenceFor = { ref -> app.passage(ref, locale)?.silenceMs ?: 8000 },
            )
        } ?: return app.player.stop()

        val copy = Copy(context, app)
        val reading = app.readingLocale(context)
        val covers = steps.coverMysteries()
        // A skin that keeps to text on screen still gives the lock screen a cover.
        val style = Skin.of(app.settings.skin).artwork ?: ArtworkStyle.CLASSIC
        val entries = queue.mapIndexed { index, entry ->
            val step = steps[index]
            val cover = covers[index]
            PlayerStep(
                id = entry.id,
                title = copy.heading(step),
                subtitle = cover?.takeIf { step.decade != null }?.let { app.content.mystery(it)?.title(reading) },
                parts = entry.parts.map { part ->
                    val uri = part.file?.let { pack.uri(it) ?: scripture?.uri(it) }
                    PlayerPart(uri, part.gapAfterMs, part.durationMs)
                },
                artwork = cover?.let { Artwork.of(it, style) }?.let { Media.uri(Media.path(it)) },
            )
        }
        app.player.onStep = { index ->
            if (index != position) {
                moveTo(index)
            }
        }
        app.player.onEnd = ::finish
        audioQueue = app.player.start(entries, position, app.settings.rate, copy.set(plan.set), "Sanctum Rosarium")
    }
}
