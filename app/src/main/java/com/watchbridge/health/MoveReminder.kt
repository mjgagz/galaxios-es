package com.watchbridge.health

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.watchbridge.MainActivity
import com.watchbridge.R
import com.watchbridge.ancs.AncsConstants
import com.watchbridge.notification.NotificationChannels
import com.watchbridge.phone.DoNotDisturb
import com.watchbridge.settings.SettingsManager
import com.watchbridge.workout.WorkoutRecorder
import java.time.LocalDateTime

/** Periodic sedentary alert ("Hora de moverte") using passive step records already stored on watch. */
object MoveReminder {
    private const val PREFS = "move_reminder"
    private const val KEY_LAST_REMINDED = "last_reminded_at"
    private const val NOTIFICATION_ID = 11
    const val MIN_STEPS_IN_WINDOW = 20

    fun shouldRemind(
        nowEpochS: Long,
        localHour: Int,
        enabled: Boolean,
        recording: Boolean,
        onWrist: Boolean?,
        asleep: Boolean,
        dnd: Boolean,
        workoutRunning: Boolean,
        stepsInWindow: Double,
        onWristSinceS: Long,
        lastRemindedAtS: Long,
        intervalMinutes: Int
    ): Boolean {
        if (!enabled || !recording) return false
        if (localHour !in 9..21) return false
        if (onWrist == false || asleep || dnd || workoutRunning) return false
        val windowS = intervalMinutes.coerceIn(30, 120) * 60L
        if (stepsInWindow >= MIN_STEPS_IN_WINDOW) return false
        if (nowEpochS - onWristSinceS < windowS) return false
        if (nowEpochS - lastRemindedAtS < windowS) return false
        return true
    }

    fun checkAndNotify(
        context: Context,
        settings: SettingsManager,
        onWrist: Boolean?,
        onWristSinceS: Long
    ) {
        val interval = settings.moveReminderMinutes.coerceIn(30, 120)
        val now = System.currentTimeMillis() / 1000
        val store = HealthStore.get(context)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val lastReminded = prefs.getLong(KEY_LAST_REMINDED, 0L)
        val steps = store.total(HealthType.STEPS, now - interval * 60L)
        val remind = shouldRemind(
            nowEpochS = now,
            localHour = LocalDateTime.now().hour,
            enabled = settings.isMoveReminderEnabled,
            recording = HealthRecorder.isEnabled(context),
            onWrist = onWrist,
            asleep = store.asleepSince != 0L,
            dnd = DoNotDisturb.isOn(context),
            workoutRunning = WorkoutRecorder.live.value.isRunning,
            stepsInWindow = steps,
            onWristSinceS = onWristSinceS,
            lastRemindedAtS = lastReminded,
            intervalMinutes = interval
        )
        if (!remind) return

        prefs.edit().putLong(KEY_LAST_REMINDED, now).apply()
        val open = PendingIntent.getActivity(
            context, NOTIFICATION_ID, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val channel = NotificationChannels.channelForCategory(
            AncsConstants.CATEGORY_HEALTH_AND_FITNESS, vibrate = settings.isVibrationEnabled
        )
        val notification = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_steps)
            .setContentTitle("Hora de moverte")
            .setContentText("Llevas $interval min sin caminar. ¡Estírate un minuto!")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification)
    }
}
