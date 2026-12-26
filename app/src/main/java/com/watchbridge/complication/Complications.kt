package com.watchbridge.complication

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.text.format.DateFormat
import androidx.annotation.DrawableRes
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.NoDataComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import com.watchbridge.MainActivity
import com.watchbridge.R
import com.watchbridge.health.HealthRecorder
import com.watchbridge.health.HealthStore
import com.watchbridge.health.HealthSummary
import com.watchbridge.health.SleepSession
import com.watchbridge.phone.Agenda
import com.watchbridge.phone.Condition
import com.watchbridge.phone.PhoneBattery
import com.watchbridge.phone.PhoneLink
import com.watchbridge.service.WatchBridgeService
import com.watchbridge.ui.FindPhoneActivity
import com.watchbridge.ui.GlanceActivity
import com.watchbridge.ui.screens.timeOfDay
import java.util.Date

/** What Galaxios offers for the watch face: the iPhone's battery, the weather, the next event, health. */
object Complications {
    fun update(context: Context) = update(
        context, PhoneBatteryComplication::class.java, WeatherComplication::class.java,
        NextEventComplication::class.java
    )

    /** New steps, heart rates, or sleep. */
    fun updateHealth(context: Context) =
        update(context, StepsComplication::class.java, HeartRateComplication::class.java, SleepComplication::class.java)

    private fun update(context: Context, vararg sources: Class<out PhoneComplication>) = sources.forEach {
        ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, it)).requestUpdateAll()
    }
}

abstract class PhoneComplication : ComplicationDataSourceService() {
    protected abstract fun data(type: ComplicationType): ComplicationData?

    override fun onComplicationRequest(request: ComplicationRequest, listener: ComplicationRequestListener) =
        listener.onComplicationData(data(request.complicationType) ?: NoDataComplicationData())

    protected fun text(value: String) = PlainComplicationText.Builder(value).build()

    protected fun image(@DrawableRes icon: Int) =
        MonochromaticImage.Builder(Icon.createWithResource(this, icon)).build()

    protected fun open(intent: Intent): PendingIntent = PendingIntent.getActivity(
        this, javaClass.hashCode(), intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}

class PhoneBatteryComplication : PhoneComplication() {
    override fun data(type: ComplicationType) =
        WatchBridgeService.connectionManager?.phoneBattery?.value?.let { battery(type, it) }

    override fun getPreviewData(type: ComplicationType) = battery(type, PhoneBattery(82))

    private fun battery(type: ComplicationType, battery: PhoneBattery): ComplicationData? {
        val description = text(battery.description)
        val label = text("${battery.level}%")
        val icon = image(if (battery.isCharging) R.drawable.ic_phone_charging else R.drawable.ic_phone)
        val tap = open(Intent(this, FindPhoneActivity::class.java))
        return when (type) {
            ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder(battery.level.toFloat(), 0f, 100f, description)
                .setText(label).setMonochromaticImage(icon).setTapAction(tap).build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(label, description)
                .setMonochromaticImage(icon).setTapAction(tap).build()
            else -> null
        }
    }
}

class StepsComplication : PhoneComplication() {
    override fun data(type: ComplicationType): ComplicationData? {
        if (!HealthRecorder.isEnabled(this)) return null
        return steps(type, HealthSummary.read(HealthStore.get(this)).steps, PhoneLink.stepGoal.value)
    }

    override fun getPreviewData(type: ComplicationType) = steps(type, 6240, 8000)

    private fun steps(type: ComplicationType, count: Int, goal: Int): ComplicationData? {
        val description = text("$count de $goal pasos")
        val tap = open(Intent(this, MainActivity::class.java))
        // Five digits don't fit everywhere
        val short = text(if (count < 10_000) count.toString() else "%.1fk".format(count / 1000f))
        return when (type) {
            ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder(
                count.coerceAtMost(goal).toFloat(), 0f, goal.toFloat(), description
            ).setText(short).setMonochromaticImage(image(R.drawable.ic_steps)).setTapAction(tap).build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(short, description)
                .setMonochromaticImage(image(R.drawable.ic_steps)).setTapAction(tap).build()
            else -> null
        }
    }
}

class HeartRateComplication : PhoneComplication() {
    override fun data(type: ComplicationType): ComplicationData? {
        val latest = HealthStore.get(this).latestHeartRate() ?: return null
        // An old one says nothing about now
        if (System.currentTimeMillis() / 1000 - latest.start > 2 * 3600) return null
        return heart(type, latest.value.toInt())
    }

    override fun getPreviewData(type: ComplicationType) = heart(type, 68)

    private fun heart(type: ComplicationType, bpm: Int): ComplicationData? =
        if (type != ComplicationType.SHORT_TEXT) null
        else ShortTextComplicationData.Builder(text("$bpm"), text("Pulso $bpm BPM"))
            .setMonochromaticImage(image(R.drawable.ic_health))
            .setTapAction(open(Intent(this, MainActivity::class.java))).build()
}

class SleepComplication : PhoneComplication() {
    override fun data(type: ComplicationType): ComplicationData? {
        if (!HealthRecorder.isEnabled(this)) return null
        val sleep = HealthSummary.read(HealthStore.get(this)).sleep ?: return null
        val fmt = DateFormat.getTimeFormat(this)
        return sleepData(
            type, sleep, PhoneLink.sleepGoalMinutes.value.coerceAtLeast(1),
            fmt.format(Date(sleep.start * 1000)), fmt.format(Date(sleep.end * 1000))
        )
    }

    override fun getPreviewData(type: ComplicationType) = sleepData(
        type, SleepSession(0, 7 * 3600L + 30 * 60L, 7 * 3600L + 30 * 60L, 1), 480, "23:15", "06:45"
    )

    private fun sleepData(
        type: ComplicationType, sleep: SleepSession, goalMinutes: Int, start: String, end: String
    ): ComplicationData? {
        val totalMinutes = (sleep.asleepSeconds / 60L).toInt()
        val h = totalMinutes / 60
        val m = totalMinutes % 60
        val shortText = text(
            when {
                h > 0 && m > 0 -> "${h}h%02d".format(m)
                h > 0 -> "$h h"
                else -> "${m}m"
            }
        )
        val duration = when {
            h > 0 && m > 0 -> "$h h $m min"
            h > 0 -> "$h h"
            else -> "$m min"
        }
        val description = text("Sueño $duration, $start–$end")
        val icon = image(R.drawable.ic_w_moon)
        val tap = open(Intent(this, MainActivity::class.java))
        return when (type) {
            ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder(
                totalMinutes.coerceAtMost(goalMinutes).toFloat(), 0f, goalMinutes.toFloat(), description
            ).setText(shortText).setMonochromaticImage(icon).setTapAction(tap).build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(shortText, description)
                .setMonochromaticImage(icon).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(
                text("$duration · $start–$end"), description
            ).setTitle(text("Sueño")).setMonochromaticImage(icon).setTapAction(tap).build()
            else -> null
        }
    }
}

class WeatherComplication : PhoneComplication() {
    override fun data(type: ComplicationType): ComplicationData? {
        val time = System.currentTimeMillis() / 1000
        val weather = PhoneLink.weather.value?.takeUnless { it.isOld(time) } ?: return null
        val (temperature, condition) = weather.now(time)
        return weather(type, temperature, condition, weather.high, weather.low)
    }

    override fun getPreviewData(type: ComplicationType) = weather(type, 24, Condition.SUNNY, 28, 19)

    private fun weather(
        type: ComplicationType, temperature: Int, condition: Condition, high: Int, low: Int
    ): ComplicationData? {
        val description = text("$temperature grados, ${condition.title}")
        val tap = open(GlanceActivity.intent(this, calendar = false))
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(text("$temperature°"), description)
                .setMonochromaticImage(image(condition.icon)).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(
                text("$temperature° ${condition.title}"), description
            ).setTitle(text("Máx:$high° Mín:$low°")).setMonochromaticImage(image(condition.icon)).setTapAction(tap).build()
            else -> null
        }
    }
}

class NextEventComplication : PhoneComplication() {
    override fun data(type: ComplicationType): ComplicationData? {
        val agenda = PhoneLink.agenda.value ?: return null
        return event(type, agenda.next(System.currentTimeMillis() / 1000))
    }

    override fun getPreviewData(type: ComplicationType) =
        event(type, Agenda.Event("Comida con Sam", "", System.currentTimeMillis() / 1000 + 3600, 0, false, 0))

    private fun event(type: ComplicationType, next: Agenda.Event?): ComplicationData? {
        val tap = open(GlanceActivity.intent(this, calendar = true))
        val time = next?.let { timeOfDay(this, it.start) } ?: ""
        val description = text(next?.let { "${it.title}, $time" } ?: "Sin eventos próximos")
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(text(time.ifEmpty { "Libre" }), description)
                .setMonochromaticImage(image(R.drawable.ic_calendar)).setTapAction(tap).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(
                text(next?.title ?: "Sin eventos próximos"), description
            ).apply { if (next != null) setTitle(text(time)) }
                .setMonochromaticImage(image(R.drawable.ic_calendar)).setTapAction(tap).build()
            else -> null
        }
    }
}
