package dev.taqi.dn_calendar

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.CalendarContract
import android.provider.CalendarContract.Events
import android.util.Log
import androidx.annotation.Keep
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * The Android side of dn_calendar, called from the C++ bridge over JNI by
 * name: every entry point is @Keep and @JvmStatic so shrinking leaves it.
 *
 * Android's calendar editor is another app, opened with an insert intent.
 * It can't tell us whether the user saved, so every answer here is final
 * and immediate: no callback into Dart, nothing to break on hot restart.
 */
object DnCalendarBridge {
    private const val TAG = "DnCalendar"
    private const val DAY_MS = 24L * 60 * 60 * 1000

    // Same numbers as lib/src/codec.dart.
    private const val LAUNCHED = 1
    private const val UNAVAILABLE = 2
    private const val INVALID = 4

    /** Set by DnCalendarPlugin when the engine attaches. */
    @Volatile
    @JvmStatic
    var appContext: Context? = null

    private fun insertIntent(): Intent =
        Intent(Intent.ACTION_INSERT).setData(Events.CONTENT_URI)

    @Keep
    @JvmStatic
    fun isAvailable(): Int {
        val ctx = appContext ?: return 0
        return if (insertIntent().resolveActivity(ctx.packageManager) != null) 1 else 0
    }

    /**
     * [jsonBytes] is UTF-8. It arrives as bytes, not a jstring, because
     * JNI's NewStringUTF takes "modified UTF-8" and rejects 4-byte
     * characters such as emoji.
     */
    @Keep
    @JvmStatic
    fun addEvent(jsonBytes: ByteArray): Int {
        val ctx = appContext ?: run {
            Log.e(TAG, "no context: DnCalendarPlugin was not attached")
            return UNAVAILABLE
        }
        val intent = try {
            buildIntent(JSONObject(String(jsonBytes, Charsets.UTF_8)))
        } catch (e: Exception) {
            Log.e(TAG, "invalid event: ${e.message}")
            return INVALID
        } ?: return INVALID

        // The application context has no task of its own.
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            ctx.startActivity(intent)
            LAUNCHED
        } catch (e: ActivityNotFoundException) {
            Log.w(TAG, "no calendar app handles new events")
            UNAVAILABLE
        } catch (e: SecurityException) {
            Log.e(TAG, "calendar app refused the intent: ${e.message}")
            UNAVAILABLE
        }
    }

    private fun JSONObject.str(key: String): String? =
        if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }

    internal fun buildIntent(o: JSONObject): Intent? {
        val title = o.str("title")?.trim()
        if (title.isNullOrEmpty()) return null
        val allDay = o.optBoolean("allDay", false)
        val begin = o.getLong("startMs")
        var end = o.getLong("endMs")
        if (allDay) {
            // Dart sends the dates at UTC midnight with an inclusive last day;
            // Android's all-day events are UTC-midnight based and end-exclusive.
            end += DAY_MS
        }

        val intent = insertIntent()
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
            .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, allDay)
            .putExtra(Events.TITLE, title)

        val notes = o.str("notes")
        val url = o.str("url")
        val description = listOfNotNull(notes, url).joinToString("\n\n")
        if (description.isNotEmpty()) intent.putExtra(Events.DESCRIPTION, description)
        o.str("location")?.let { intent.putExtra(Events.EVENT_LOCATION, it) }
        if (allDay) intent.putExtra(Events.EVENT_TIMEZONE, "UTC")

        rrule(o, allDay)?.let { intent.putExtra(Events.RRULE, it) }
        // Alerts: the insert intent has no reliable way to set reminders.
        return intent
    }

    internal fun rrule(o: JSONObject, allDay: Boolean): String? {
        val freq = when (o.str("recurrence")) {
            "daily" -> "DAILY"
            "weekly" -> "WEEKLY"
            "monthly" -> "MONTHLY"
            "yearly" -> "YEARLY"
            else -> return null
        }
        if (o.isNull("recurrenceEndMs") || !o.has("recurrenceEndMs")) return "FREQ=$freq"
        // A plain date at UTC midnight: the last day the event may occur on.
        val untilDay = Date(o.getLong("recurrenceEndMs"))
        val fmt = SimpleDateFormat(if (allDay) "yyyyMMdd" else "yyyyMMdd'T'235959'Z'", Locale.US)
        fmt.timeZone = TimeZone.getTimeZone("UTC")
        return "FREQ=$freq;UNTIL=${fmt.format(untilDay)}"
    }
}
