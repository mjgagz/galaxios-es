package com.watchbridge.health

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MoveReminderTest {

    private fun check(
        nowEpochS: Long = 10_000L,
        localHour: Int = 14,
        enabled: Boolean = true,
        recording: Boolean = true,
        onWrist: Boolean? = true,
        asleep: Boolean = false,
        dnd: Boolean = false,
        workoutRunning: Boolean = false,
        stepsInWindow: Double = 5.0,
        onWristSinceS: Long = 0L,
        lastRemindedAtS: Long = 0L,
        intervalMinutes: Int = 50
    ) = MoveReminder.shouldRemind(
        nowEpochS, localHour, enabled, recording, onWrist, asleep, dnd,
        workoutRunning, stepsInWindow, onWristSinceS, lastRemindedAtS, intervalMinutes
    )

    @Test
    fun firesWhenInactivePastInterval() {
        assertTrue(check(stepsInWindow = 0.0, onWristSinceS = 10_000L - 50 * 60L, lastRemindedAtS = 0L))
        assertTrue(check(onWrist = null, stepsInWindow = 19.0))
    }

    @Test
    fun blocksWhenEnoughStepsOrOutsideHours() {
        assertFalse(check(stepsInWindow = 20.0))
        assertFalse(check(localHour = 8))
        assertFalse(check(localHour = 22))
        assertTrue(check(localHour = 9))
        assertTrue(check(localHour = 21))
    }

    @Test
    fun blocksWhenOffWristAsleepDndOrWorkout() {
        assertFalse(check(enabled = false))
        assertFalse(check(recording = false))
        assertFalse(check(onWrist = false))
        assertFalse(check(asleep = true))
        assertFalse(check(dnd = true))
        assertFalse(check(workoutRunning = true))
    }

    @Test
    fun respectsOnWristSinceAndCooldown() {
        assertFalse(check(onWristSinceS = 10_000L - 20 * 60L))
        assertFalse(check(lastRemindedAtS = 10_000L - 49 * 60L))
        assertTrue(check(lastRemindedAtS = 10_000L - 50 * 60L))
    }
}
