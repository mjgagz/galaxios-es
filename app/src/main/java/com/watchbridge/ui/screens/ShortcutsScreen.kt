package com.watchbridge.ui.screens

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.watchbridge.R
import com.watchbridge.phone.PhoneLink
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors

/**
 * The iPhone's shortcuts, chosen in its app. iOS lets an app run a shortcut only while it's on
 * the screen, so with the iPhone locked a tap brings a notification there that runs it.
 */
@Composable
fun ShortcutsScreen() {
    val connected by PhoneLink.connected.collectAsState()
    val names by PhoneLink.shortcuts.collectAsState()
    val answer by PhoneLink.shortcutAnswer.collectAsState()
    var status by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) { PhoneLink.clearShortcutAnswer() }

    WatchList("Atajos", SystemColors.Indigo) {
        if (!connected) item { Footnote("Abre Galaxios en el iPhone para usarlos.", SystemColors.Orange) }
        (answer ?: status)?.let { item { Footnote(it) } }
        names.forEach { name ->
            item {
                CapsuleButton(name, color = SystemColors.Indigo, icon = R.drawable.ic_shortcuts, enabled = connected) {
                    status = if (PhoneLink.runShortcut(name)) "Solicitando al iPhone…" else "La app del iPhone no está conectada."
                }
            }
        }
        if (names.isEmpty()) {
            item { Footnote("Elige atajos en Galaxios del iPhone, en Reloj > Atajos en el reloj.") }
        } else {
            item {
                Footnote("Se ejecutan en el iPhone. Si Galaxios no está abierta ahí, toca su notificación para ejecutarlo.")
            }
        }
    }
}
