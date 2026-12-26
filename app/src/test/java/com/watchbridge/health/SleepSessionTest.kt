package com.watchbridge.health

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SleepSessionTest {

    private fun sleep(start: Long, end: Long, id: Long = 0) =
        HealthRecord(HealthType.SLEEP, start, end, 1.0, id)

    @Test
    fun singleContinuousNight() {
        val start = 23 * 3600L + 15 * 60L
        val end = 30 * 3600L + 45 * 60L // next day 06:45
        val sessions = SleepSession.cluster(listOf(sleep(start, end)))
        assertEquals(listOf(SleepSession(start, end, 7 * 3600L + 30 * 60L, 1)), sessions)
        assertEquals(sessions[0], SleepSession.primarySession(sessions))
    }

    @Test
    fun mergesBriefAwakeningWithinTwoHours() {
        val firstStart = 23 * 3600L
        val firstEnd = 26 * 3600L + 30 * 60L // 02:30
        val secondStart = 26 * 3600L + 55 * 60L // 02:55 (25 min gap)
        val secondEnd = 30 * 3600L + 40 * 60L // 06:40
        val sessions = SleepSession.cluster(listOf(sleep(secondStart, secondEnd), sleep(firstStart, firstEnd)))
        assertEquals(
            listOf(SleepSession(firstStart, secondEnd, 7 * 3600L + 15 * 60L, 2)),
            sessions
        )
    }

    @Test
    fun keepsAfternoonNapSeparateAndPicksNightAsPrimary() {
        val nightStart = 23 * 3600L + 15 * 60L
        val nightEnd = 30 * 3600L + 45 * 60L // 06:45
        val napStart = 38 * 3600L // 14:00
        val napEnd = 38 * 3600L + 50 * 60L // 14:50
        val records = listOf(sleep(nightStart, nightEnd), sleep(napStart, napEnd))
        val sessions = SleepSession.cluster(records)
        assertEquals(2, sessions.size)
        assertEquals(SleepSession(nightStart, nightEnd, 7 * 3600L + 30 * 60L, 1), sessions[0])
        assertEquals(SleepSession(napStart, napEnd, 50 * 60L, 1), sessions[1])
        assertEquals(sessions[0], SleepSession.primary(records))
    }

    @Test
    fun avoidsDoubleCountingOverlappingSegments() {
        val records = listOf(
            sleep(1000L, 5000L),
            sleep(4000L, 7000L),
            sleep(4200L, 4800L)
        )
        val sessions = SleepSession.cluster(records)
        assertEquals(listOf(SleepSession(1000L, 7000L, 6000L, 3)), sessions)
    }

    @Test
    fun ignoresEmptyNonSleepAndZeroDuration() {
        assertTrue(SleepSession.cluster(emptyList()).isEmpty())
        assertNull(SleepSession.primary(emptyList()))
        val nonSleep = listOf(
            HealthRecord(HealthType.STEPS, 100L, 500L, 200.0),
            sleep(1000L, 1000L),
            sleep(2000L, 1500L)
        )
        assertTrue(SleepSession.cluster(nonSleep).isEmpty())
        assertNull(SleepSession.primary(nonSleep))
    }
}
