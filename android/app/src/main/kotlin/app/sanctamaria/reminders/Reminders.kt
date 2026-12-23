package app.sanctamaria.reminders

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.net.toUri
import app.sanctamaria.MainActivity
import app.sanctamaria.R
import app.sanctamaria.core.data.Settings
import app.sanctamaria.model.stateStore
import app.sanctamaria.widget.TodayWidgetReceiver
import java.time.LocalTime
import java.time.ZonedDateTime

/** The daily notifications the settings ask for. */
object Reminders {
    /** The channel every version has used, so what the person silenced stays silenced. */
    private const val CHANNEL = "reminders"

    enum class Kind(val title: Int, val body: Int, val link: String) {
        ROSARY(R.string.reminders_rosary_title, R.string.reminders_rosary_body, "sanctamaria://today"),
        AUXILIUM(R.string.reminders_auxilium_title, R.string.reminders_auxilium_body, "sanctamaria://auxilium"),
    }

    /** Minutes after midnight, or null when it is off. */
    private fun Settings.minutes(kind: Kind): Int? = when (kind) {
        Kind.ROSARY -> rosaryReminderAt.takeIf { rosaryReminder }
        Kind.AUXILIUM -> auxiliumReminderAt.takeIf { auxilium && auxiliumReminder }
    }

    fun next(minutes: Int, from: ZonedDateTime): ZonedDateTime {
        val today = from.with(LocalTime.of(minutes / 60, minutes % 60))
        return if (today.isAfter(from)) today else today.plusDays(1)
    }

    // The permission lint asks for exists from version 31 on, where the exact form is not used.
    @SuppressLint("MissingPermission")
    fun sync(context: Context, settings: Settings) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        for (kind in Kind.entries) {
            val minutes = settings.minutes(kind)
            val ring = ring(context, kind)
            if (minutes == null) {
                alarms.cancel(ring)
            } else {
                val at = next(minutes, ZonedDateTime.now()).toInstant().toEpochMilli()
                // To the minute where that needs no permission; later versions give it a margin.
                if (Build.VERSION.SDK_INT < 31) {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, ring)
                } else {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, ring)
                }
            }
        }
    }

    fun isAllowed(context: Context): Boolean = NotificationManagerCompat.from(context).areNotificationsEnabled()

    private fun ring(context: Context, kind: Kind): PendingIntent = PendingIntent.getBroadcast(
        context,
        kind.ordinal,
        Intent(context, ReminderReceiver::class.java).setAction(kind.name),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun show(context: Context, kind: Kind) {
        val isAsked = Build.VERSION.SDK_INT >= 33
        if (isAsked && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            return
        }
        val name = context.getString(R.string.reminders_channel)
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_DEFAULT))
        val open = Intent(Intent.ACTION_VIEW, kind.link.toUri(), context, MainActivity::class.java)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_reminder)
            .setColor(ContextCompat.getColor(context, R.color.reminder))
            .setContentTitle(context.getString(kind.title))
            .setContentText(context.getString(kind.body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    kind.ordinal,
                    open,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            .build()
        NotificationManagerCompat.from(context).notify(kind.ordinal, notification)
    }
}

/** Shows a reminder and leaves tomorrow's set; and sets them again after whatever clears or moves alarms. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val settings = try {
            stateStore(context).settings()
        } catch (error: Exception) {
            Log.e("Reminders", "Settings could not be read", error)
            return
        }
        Reminders.Kind.entries.find { it.name == intent.action }?.let { Reminders.show(context, it) }
        Reminders.sync(context, settings)
        // Another date or time zone can be another day, with other mysteries.
        TodayWidgetReceiver.update(context)
    }
}
