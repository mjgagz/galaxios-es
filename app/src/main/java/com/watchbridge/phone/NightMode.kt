package com.watchbridge.phone

import android.content.Context

/** Manages watch Focus / Night Mode state while preserving daytime DND and display settings. */
object NightMode {
    private const val PREFS = "night_mode"
    private const val KEY_ACTIVE = "active"
    private const val KEY_HAS_DND = "has_dnd"
    private const val KEY_SAVED_DND = "saved_dnd"
    private const val KEY_HAS_DISPLAY = "has_display"
    private const val KEY_AUTO = "auto"
    private const val KEY_BRIGHT = "bright"
    private const val KEY_AOD = "aod"
    private const val KEY_RAISE = "raise"

    data class NightModeState(
        val active: Boolean = false,
        val savedDnd: Boolean? = null,
        val savedDisplay: WatchSettings.DisplaySnapshot? = null
    )

    data class Transition(
        val nextState: NightModeState,
        val applyDnd: Boolean? = null,
        val applyNightDisplay: Boolean = false,
        val restoreDisplay: WatchSettings.DisplaySnapshot? = null
    )

    fun computeTransition(
        current: NightModeState,
        on: Boolean,
        dnd: Boolean,
        dim: Boolean,
        currentDnd: Boolean,
        currentDisplay: WatchSettings.DisplaySnapshot
    ): Transition {
        if (on) {
            if (!dnd && !dim) return Transition(current)
            val savedDnd = if (dnd && current.savedDnd == null) currentDnd else current.savedDnd
            val savedDisplay = if (dim && current.savedDisplay == null) currentDisplay else current.savedDisplay
            return Transition(
                nextState = NightModeState(active = true, savedDnd = savedDnd, savedDisplay = savedDisplay),
                applyDnd = if (dnd) true else null,
                applyNightDisplay = dim
            )
        }
        if (current.active) {
            return Transition(
                nextState = NightModeState(),
                applyDnd = current.savedDnd,
                restoreDisplay = current.savedDisplay
            )
        }
        return Transition(
            nextState = NightModeState(),
            applyDnd = if (!dnd) false else null
        )
    }

    fun isActive(context: Context): Boolean = prefs(context).getBoolean(KEY_ACTIVE, false)

    fun apply(context: Context, on: Boolean, dnd: Boolean, dim: Boolean) {
        val current = load(context)
        val transition = computeTransition(
            current = current,
            on = on,
            dnd = dnd,
            dim = dim,
            currentDnd = DoNotDisturb.isOn(context),
            currentDisplay = if (dim && current.savedDisplay == null) {
                WatchSettings.readDisplaySnapshot(context)
            } else {
                WatchSettings.DisplaySnapshot()
            }
        )
        save(context, transition.nextState)
        transition.restoreDisplay?.let { WatchSettings.restoreDisplaySnapshot(context, it) }
        if (transition.applyNightDisplay) WatchSettings.applyNightDisplay(context)
        transition.applyDnd?.let { DoNotDisturb.set(context, it) }
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(context: Context): NightModeState {
        val p = prefs(context)
        val savedDnd = if (p.getBoolean(KEY_HAS_DND, false)) p.getBoolean(KEY_SAVED_DND, false) else null
        val savedDisplay = if (p.getBoolean(KEY_HAS_DISPLAY, false)) {
            WatchSettings.DisplaySnapshot(
                autoBrightness = p.getInt(KEY_AUTO, -1).takeIf { it >= 0 },
                brightness = p.getInt(KEY_BRIGHT, -1).takeIf { it >= 0 },
                aod = p.getInt(KEY_AOD, -1).takeIf { it >= 0 },
                raiseToWake = p.getInt(KEY_RAISE, -1).takeIf { it >= 0 }
            )
        } else null
        return NightModeState(p.getBoolean(KEY_ACTIVE, false), savedDnd, savedDisplay)
    }

    private fun save(context: Context, state: NightModeState) {
        val editor = prefs(context).edit().putBoolean(KEY_ACTIVE, state.active)
        if (state.savedDnd != null) {
            editor.putBoolean(KEY_HAS_DND, true).putBoolean(KEY_SAVED_DND, state.savedDnd)
        } else {
            editor.remove(KEY_HAS_DND).remove(KEY_SAVED_DND)
        }
        val d = state.savedDisplay
        if (d != null) {
            editor.putBoolean(KEY_HAS_DISPLAY, true)
                .putInt(KEY_AUTO, d.autoBrightness ?: -1)
                .putInt(KEY_BRIGHT, d.brightness ?: -1)
                .putInt(KEY_AOD, d.aod ?: -1)
                .putInt(KEY_RAISE, d.raiseToWake ?: -1)
        } else {
            editor.remove(KEY_HAS_DISPLAY).remove(KEY_AUTO).remove(KEY_BRIGHT).remove(KEY_AOD).remove(KEY_RAISE)
        }
        editor.apply()
    }
}
