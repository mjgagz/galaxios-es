package com.watchbridge.health

import java.time.LocalDate
import java.time.ZoneId

/** Today so far, as the watch recorded it. */
data class HealthSummary(
    val steps: Int = 0,
    val distanceM: Double = 0.0,
    val floors: Int = 0,
    val bpm: Int? = null,
    val bpmAt: Long = 0,
    /** The lowest and highest heart rate. */
    val range: IntRange? = null,
    val sleep: SleepSession? = null,
    val sleepSessions: Int = 0,
    val asleepSince: Long = 0,
    val waiting: Int = 0,
    val syncedAt: Long = 0
) {
    companion object {
        fun read(store: HealthStore): HealthSummary {
            val zone = ZoneId.systemDefault()
            val today = LocalDate.now(zone)
            val midnight = today.atStartOfDay(zone).toEpochSecond()
            val tomorrow = today.plusDays(1).atStartOfDay(zone).toEpochSecond()
            val sessions = SleepSession.cluster(
                store.sleepRecordsEndingIn(midnight - SleepSession.DAY_SHIFT_S, tomorrow - SleepSession.DAY_SHIFT_S)
            )
            val heart = store.latestHeartRate()
            return HealthSummary(
                steps = store.total(HealthType.STEPS, midnight).toInt(),
                distanceM = store.total(HealthType.DISTANCE, midnight),
                floors = store.total(HealthType.FLOORS, midnight).toInt(),
                bpm = heart?.value?.toInt(),
                bpmAt = heart?.start ?: 0,
                range = store.heartRateRange(midnight),
                sleep = SleepSession.primarySession(sessions),
                sleepSessions = sessions.size,
                asleepSince = store.asleepSince,
                waiting = store.waitingCount(),
                syncedAt = store.ackedAt
            )
        }
    }
}
