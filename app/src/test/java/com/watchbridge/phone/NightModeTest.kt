package com.watchbridge.phone

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NightModeTest {

    private val daytime = WatchSettings.DisplaySnapshot(
        autoBrightness = 1,
        brightness = 140,
        aod = 1,
        raiseToWake = 1
    )

    @Test
    fun activatesSavesDaytimeAndAppliesNightSettings() {
        val t = NightMode.computeTransition(
            current = NightMode.NightModeState(),
            on = true,
            dnd = true,
            dim = true,
            currentDnd = false,
            currentDisplay = daytime
        )
        assertTrue(t.nextState.active)
        assertEquals(false, t.nextState.savedDnd)
        assertEquals(daytime, t.nextState.savedDisplay)
        assertEquals(true, t.applyDnd)
        assertTrue(t.applyNightDisplay)
        assertNull(t.restoreDisplay)
    }

    @Test
    fun repeatedOnDoesNotOverwriteSavedDaytimeSnapshot() {
        val initial = NightMode.NightModeState(active = true, savedDnd = false, savedDisplay = daytime)
        val alreadyDimmed = WatchSettings.DisplaySnapshot(autoBrightness = 0, brightness = 10, aod = 0, raiseToWake = 0)
        val t = NightMode.computeTransition(
            current = initial,
            on = true,
            dnd = true,
            dim = true,
            currentDnd = true,
            currentDisplay = alreadyDimmed
        )
        assertEquals(false, t.nextState.savedDnd)
        assertEquals(daytime, t.nextState.savedDisplay)
        assertTrue(t.nextState.active)
    }

    @Test
    fun deactivatingRestoresSavedDndAndDisplay() {
        val active = NightMode.NightModeState(active = true, savedDnd = false, savedDisplay = daytime)
        val t = NightMode.computeTransition(
            current = active,
            on = false,
            dnd = false,
            dim = false,
            currentDnd = true,
            currentDisplay = WatchSettings.DisplaySnapshot()
        )
        assertFalse(t.nextState.active)
        assertNull(t.nextState.savedDnd)
        assertNull(t.nextState.savedDisplay)
        assertEquals(false, t.applyDnd)
        assertEquals(daytime, t.restoreDisplay)
        assertFalse(t.applyNightDisplay)
    }

    @Test
    fun degradesCleanlyWithoutSecureSettings() {
        val partial = WatchSettings.DisplaySnapshot(autoBrightness = 0, brightness = 180, aod = null, raiseToWake = null)
        val onTransition = NightMode.computeTransition(
            current = NightMode.NightModeState(),
            on = true,
            dnd = true,
            dim = true,
            currentDnd = false,
            currentDisplay = partial
        )
        assertEquals(partial, onTransition.nextState.savedDisplay)
        val offTransition = NightMode.computeTransition(
            current = onTransition.nextState,
            on = false,
            dnd = false,
            dim = false,
            currentDnd = true,
            currentDisplay = WatchSettings.DisplaySnapshot()
        )
        assertEquals(partial, offTransition.restoreDisplay)
        assertNull(offTransition.restoreDisplay?.aod)
        assertNull(offTransition.restoreDisplay?.raiseToWake)
    }

    @Test
    fun inactiveOffWithDndFalseTurnsOffDnd() {
        val t = NightMode.computeTransition(
            current = NightMode.NightModeState(),
            on = false,
            dnd = false,
            dim = false,
            currentDnd = true,
            currentDisplay = WatchSettings.DisplaySnapshot()
        )
        assertEquals(false, t.applyDnd)
        assertNull(t.restoreDisplay)
    }
}
