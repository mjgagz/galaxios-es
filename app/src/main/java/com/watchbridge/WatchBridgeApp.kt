package com.watchbridge

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import com.watchbridge.notification.NotificationChannels
import com.watchbridge.phone.PhoneLink
import com.watchbridge.settings.SettingsManager
import com.watchbridge.workout.WorkoutRecorder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class WatchBridgeApp : Application() {

    companion object {
        const val SERVICE_CHANNEL_ID = "watchbridge_service"
        const val CONNECTION_ALERTS_CHANNEL_ID = "watchbridge_connection_alerts"
        const val MEDIA_CHANNEL_ID = "watchbridge_media"
        const val PHONE_BATTERY_CHANNEL_ID = "watchbridge_phone_battery"
        const val REST_TIMER_CHANNEL_ID = "watchbridge_rest_timer"
        const val LEFT_BEHIND_CHANNEL_ID = "watchbridge_left_behind"
        const val FIND_WATCH_CHANNEL_ID = "watchbridge_find_watch"
    }

    override fun onCreate() {
        super.onCreate()
        PhoneLink.init(this)
        createServiceChannel()
        NotificationChannels.createAll(this, vibrate = SettingsManager(this).isVibrationEnabled)
        // A workout that was cut off when Android ended the app
        CoroutineScope(Dispatchers.Default).launch {
            if (WorkoutRecorder.recover(this@WatchBridgeApp) != null) PhoneLink.sendWorkouts()
        }
    }

    private fun createServiceChannel() {
        val channel = NotificationChannel(
            SERVICE_CHANNEL_ID,
            getString(R.string.notification_channel_service),
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Mantiene activa la conexión BLE"
            setShowBadge(false)
        }

        val alerts = NotificationChannel(
            CONNECTION_ALERTS_CHANNEL_ID,
            "Alertas de conexión",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Problemas que detienen las notificaciones, como Bluetooth apagado"
            setShowBadge(false)
        }

        val media = NotificationChannel(
            MEDIA_CHANNEL_ID,
            "En reproducción",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Música en tu teléfono, con controles de reproducción"
            setShowBadge(false)
        }

        val phoneBattery = NotificationChannel(
            PHONE_BATTERY_CHANNEL_ID,
            "Batería del teléfono",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Aviso cuando la batería del teléfono está baja"
            setShowBadge(false)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 200, 100, 200)
        }

        val restTimer = NotificationChannel(
            REST_TIMER_CHANNEL_ID,
            "Temporizador de descanso",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Temporizador de descanso terminado"
            setShowBadge(false)
            enableVibration(true)
            // Long, insistent: has to be felt mid-workout with the arm in motion
            vibrationPattern = longArrayOf(0, 400, 150, 400, 150, 600)
        }

        val leftBehind = NotificationChannel(
            LEFT_BEHIND_CHANNEL_ID,
            "iPhone olvidado",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Cuando el iPhone queda fuera de alcance"
            setShowBadge(false)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 300, 150, 300)
        }

        // Silent: WatchRinger plays the sound and vibrates itself
        val findWatch = NotificationChannel(
            FIND_WATCH_CHANNEL_ID,
            "Buscar mi reloj",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Cuando el iPhone busca el reloj"
            setShowBadge(false)
            setSound(null, null)
            enableVibration(false)
        }

        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannels(
            listOf(channel, alerts, media, phoneBattery, restTimer, leftBehind, findWatch)
        )
    }
}
