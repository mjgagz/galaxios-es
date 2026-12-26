package com.watchbridge.tile

import android.content.Context
import android.text.format.DateFormat
import androidx.wear.protolayout.DeviceParametersBuilders.DeviceParameters
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import com.watchbridge.MainActivity
import com.watchbridge.R
import com.watchbridge.health.HealthRecorder
import com.watchbridge.health.HealthStore
import com.watchbridge.health.HealthSummary
import com.watchbridge.phone.PhoneLink
import java.util.Date

/** Last night's sleep duration, goal ring, and start/end times. */
class SleepTileService : GlanceTile() {
    companion object {
        fun requestUpdate(context: Context) = updateTile<SleepTileService>(context)
    }

    override val icons = listOf(R.drawable.ic_w_moon)
    override val freshFor = 30 * 60_000L

    private fun formatClock(seconds: Long): String =
        DateFormat.getTimeFormat(this).format(Date(seconds * 1000))

    override fun content(device: DeviceParameters, tapped: String): LayoutElement {
        val app = open(MainActivity::class.java)
        if (!HealthRecorder.isEnabled(this)) return ring(
            0f, INDIGO,
            column(
                icon(R.drawable.ic_w_moon, 26f, INDIGO), space(4f),
                text("Sueño", 19f, bold = true),
                text("Activa Registrar salud en Galaxios", 13f, GRAY, lines = 2)
            ), app
        )
        val health = HealthSummary.read(HealthStore.get(this))
        val goalMinutes = PhoneLink.sleepGoalMinutes.value.coerceAtLeast(1)
        val sleep = health.sleep
        if (sleep != null) {
            val h = sleep.asleepSeconds / 3600
            val m = (sleep.asleepSeconds % 3600) / 60
            val duration = when {
                h > 0 && m > 0 -> "${h}h ${m}m"
                h > 0 -> "$h h"
                else -> "$m min"
            }
            val progress = sleep.asleepSeconds.toFloat() / (goalMinutes * 60f)
            return ring(
                progress, INDIGO,
                column(
                    icon(R.drawable.ic_w_moon, 20f, INDIGO),
                    space(2f),
                    text(duration, 29f, bold = true),
                    space(4f),
                    text("Inicio ${formatClock(sleep.start)}", 13f, GRAY),
                    text("Fin ${formatClock(sleep.end)}", 13f, GRAY)
                ), app
            )
        }
        if (health.asleepSince != 0L) {
            return ring(
                0f, INDIGO,
                column(
                    icon(R.drawable.ic_w_moon, 24f, INDIGO), space(4f),
                    text("Durmiendo", 19f, bold = true),
                    text("desde ${formatClock(health.asleepSince)}", 13f, GRAY)
                ), app
            )
        }
        return ring(
            0f, INDIGO,
            column(
                icon(R.drawable.ic_w_moon, 24f, INDIGO), space(4f),
                text("-- h", 26f, bold = true),
                text("Usa el reloj al dormir", 13f, GRAY, lines = 2)
            ), app
        )
    }
}
