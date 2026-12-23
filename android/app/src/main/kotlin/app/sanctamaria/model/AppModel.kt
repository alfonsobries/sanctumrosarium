package app.sanctamaria.model

import android.content.Context
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.sanctamaria.R
import app.sanctamaria.RosaryApplication
import app.sanctamaria.core.content.Auxilium
import app.sanctamaria.core.content.LearnContent
import app.sanctamaria.core.content.Passage
import app.sanctamaria.core.content.PrayerBook
import app.sanctamaria.core.content.RosaryContent
import app.sanctamaria.core.data.Journal
import app.sanctamaria.core.data.JournalEntry
import app.sanctamaria.core.data.JournalTotals
import app.sanctamaria.core.data.SavedSession
import app.sanctamaria.core.data.SessionPlan
import app.sanctamaria.core.data.Settings
import app.sanctamaria.core.data.StateStore
import app.sanctamaria.core.engine.MysterySet
import app.sanctamaria.core.engine.PrayerLocale
import app.sanctamaria.core.engine.Scope
import app.sanctamaria.core.engine.mysterySetFor
import app.sanctamaria.reminders.Reminders
import app.sanctamaria.ui.Route
import app.sanctamaria.widget.TodayWidgetReceiver
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * What the whole app shares: the choices, the journal and the Rosary in progress. It belongs
 * to the process and is used from the main thread.
 */
class AppModel(
    val app: RosaryApplication,
    val content: RosaryContent,
    private val store: StateStore,
    private val openJournal: () -> Journal,
    private val remindersEnabled: Boolean = true,
    val now: () -> Instant = Instant::now,
) {
    var settings: Settings by mutableStateOf(Settings())
        private set
    var prayer: PrayerModel? by mutableStateOf(null)
        private set

    /** Changes each time the journal does, so the screens that read it read again. */
    var journalRevision by mutableIntStateOf(0)
        private set
    var isJournalUnavailable by mutableStateOf(false)
        private set

    /** Where a notification, a link or a widget asked to go, until the screen gets there. */
    var requested: Route? by mutableStateOf(null)

    val player get() = app.player
    var today: LocalDate by mutableStateOf(date())
        private set
    val todaySet: MysterySet get() = mysterySetFor(today, settings.luminous)

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    /** One at a time and in order, away from the main thread. */
    private val disk = Dispatchers.IO.limitedParallelism(1)
    private var journal: Journal? = null

    /**
     * What was chosen before is on disk but could not be read. Until it is, or until the person
     * chooses something, nothing that follows from the settings changes: not the reminders.
     */
    private var isStateUnread = false
    private val books = HashMap<PrayerLocale, PrayerBook>()
    private val passages = HashMap<String, Map<String, Passage>>()

    init {
        settings = try {
            store.settings()
        } catch (error: Exception) {
            Log.e(TAG, "Settings could not be read", error)
            // Someone who already prayed here, not a new arrival. Nothing is written until they
            // choose something, so the next launch reads the old file again.
            isStateUnread = true
            Settings(onboarded = true)
        }
        val saved = try {
            store.session()
        } catch (error: Exception) {
            Log.e(TAG, "The Rosary in progress could not be read", error)
            null
        }
        if (saved != null && Duration.between(saved.plan.startedAt, now()) < Duration.ofHours(12)) {
            prayer = PrayerModel(saved, this)
        }
        syncReminders()
        reopenJournal()
    }

    private fun date(): LocalDate = now().atZone(ZoneId.systemDefault()).toLocalDate()

    /** Another day may have begun with the app open or behind others. */
    fun refreshDay() {
        today = date()
    }

    /** Back in front of the person: what could not be read before may be readable by now. */
    fun becomeActive() {
        refreshDay()
        reopenJournal()
        if (isStateUnread) {
            try {
                settings = store.settings()
                isStateUnread = false
            } catch (error: Exception) {
                Log.e(TAG, "Settings still cannot be read", error)
            }
        }
        syncReminders()
    }

    fun update(change: Settings.() -> Settings) {
        val old = settings
        val new = old.change()
        if (new == old) {
            return
        }
        settings = new
        isStateUnread = false
        val isWidgetOld = new.skin != old.skin || new.luminous != old.luminous || new.prayerLocale != old.prayerLocale
        persist {
            store.save(new)
            // The widget reads the saved file.
            if (isWidgetOld) {
                TodayWidgetReceiver.update(app)
            }
        }
        prayer?.settingsChanged(old)
        syncReminders()
    }

    fun syncReminders() {
        if (remindersEnabled && !isStateUnread) {
            Reminders.sync(app, settings)
        }
    }

    // region Content

    /** `es` or `en`, whichever the interface resolved to. */
    fun interfaceLanguage(context: Context): String = context.getString(R.string.interface_language)

    /** Language for reading material, which follows the interface's. */
    fun readingLocale(context: Context): PrayerLocale = when {
        interfaceLanguage(context) == "en" -> PrayerLocale.ENGLISH
        settings.prayerLocale == PrayerLocale.SPAIN -> PrayerLocale.SPAIN
        else -> PrayerLocale.MEXICO
    }

    fun book(locale: PrayerLocale): PrayerBook = books.getOrPut(locale) { content.prayers(locale) }

    fun passage(ref: String, locale: PrayerLocale): Passage? =
        passages.getOrPut(locale.scriptureLanguage) { content.passages(locale) }[ref]

    private val lessons = HashMap<String, LearnContent>()
    fun learn(context: Context): LearnContent =
        interfaceLanguage(context).let { lessons.getOrPut(it) { content.learn(it) } }

    private val devotions = HashMap<PrayerLocale, Auxilium>()
    fun auxilium(locale: PrayerLocale): Auxilium = devotions.getOrPut(locale) { content.auxilium(locale) }

    // endregion
    // region Praying

    suspend fun begin(set: MysterySet, scope: Scope = Scope.Full) {
        val counts = if (settings.reading) read(emptyMap()) { it.readingCounts() } else emptyMap()
        val plan = SessionPlan.begin(
            set = set,
            scope = scope,
            settings = settings,
            book = book(settings.prayerLocale),
            mysteries = content.mysteries(set),
            readingCounts = counts,
            now = now(),
        )
        prayer?.leave()
        player.stop()
        val session = SavedSession(plan)
        prayer = PrayerModel(session, this)
        save(session)
    }

    /** One decade: the next one of today's, so praying them apart completes the Rosary. */
    suspend fun beginDecade() {
        refreshDay()
        val prayed = entries(today, today).sumOf { it.decades }
        begin(todaySet, Scope.Decade(prayed % 5 + 1))
    }

    /** Opens a session as it stands, for demo builds. */
    fun resume(session: SavedSession) {
        prayer = PrayerModel(session, this)
    }

    fun save(session: SavedSession?) = persist { store.save(session) }

    fun endPrayer() {
        prayer?.leave()
        prayer = null
        save(null as SavedSession?)
    }

    // endregion
    // region Journal

    fun record(entry: JournalEntry) = write { it.save(entry) }

    fun remove(entry: JournalEntry) {
        // Deleted halfway, it is not offered to go on with either.
        if (prayer?.plan?.id == entry.id) {
            prayer = null
            save(null as SavedSession?)
        }
        write { it.remove(entry.id) }
    }

    suspend fun entries(from: LocalDate, to: LocalDate): List<JournalEntry> =
        read(emptyList()) { it.entries(from, to) }

    suspend fun totals(): JournalTotals = read(JournalTotals()) { it.totals() }

    /** The file can be out of reach for a moment; it is tried again each time the app returns. */
    fun reopenJournal() {
        scope.launch {
            val opened = withContext(disk) { journal != null || open() != null }
            if (opened && isJournalUnavailable) {
                journalRevision += 1
            }
            isJournalUnavailable = !opened
        }
    }

    private fun open(): Journal? = journal ?: try {
        openJournal().also { journal = it }
    } catch (error: Exception) {
        Log.e(TAG, "The journal could not be opened", error)
        null
    }

    private suspend fun <T> read(fallback: T, work: (Journal) -> T): T = withContext(disk) {
        try {
            open()?.let(work) ?: fallback
        } catch (error: Exception) {
            Log.e(TAG, "The journal could not be read", error)
            fallback
        }
    }

    private fun write(work: (Journal) -> Unit) {
        scope.launch {
            val isWritten = withContext(disk) {
                try {
                    open()?.let(work) != null
                } catch (error: Exception) {
                    Log.e(TAG, "The journal could not be written", error)
                    false
                }
            }
            if (isWritten) {
                journalRevision += 1
            }
        }
    }

    private fun persist(work: () -> Unit) {
        scope.launch(disk) {
            try {
                work()
            } catch (error: Exception) {
                Log.e(TAG, "State could not be saved", error)
            }
        }
    }

    // endregion

    companion object {
        const val TAG = "Rosary"
    }
}
