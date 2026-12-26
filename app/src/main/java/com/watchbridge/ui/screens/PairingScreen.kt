package com.watchbridge.ui.screens

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ble.BleAdvertiser
import com.watchbridge.ble.ConnectionStateMachine.State
import com.watchbridge.call.WatchCalls
import com.watchbridge.service.WatchBridgeService
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.Platter
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.Spinner
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow

@SuppressLint("MissingPermission")
@Composable
fun PairingScreen(
    onStartAdvertising: () -> Unit,
    onDeviceSelected: (BluetoothDevice) -> Unit,
    onConnected: () -> Unit
) {
    val context = LocalContext.current
    val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

    val notStarted = remember { MutableStateFlow(State.IDLE) }
    val state by (WatchBridgeService.stateMachine?.state ?: notStarted).collectAsState()
    val notAdvertising = remember { MutableStateFlow(BleAdvertiser.State.IDLE) }
    val advertiser by (WatchBridgeService.advertiser?.state ?: notAdvertising).collectAsState()
    val paired = adapter?.bondedDevices?.toList().orEmpty()

    // With "Calls on Watch" on, pairing ends with one more step: making the watch the
    // phone's call audio. Often that link comes up with the pairing; this covers when it doesn't.
    var showCallStep by remember { mutableStateOf(false) }

    LaunchedEffect(state) {
        if (state == State.READY) {
            delay(500)
            if (WatchCalls.isEnabled(context)) showCallStep = true else onConnected()
        }
    }

    if (showCallStep) return WatchList("Vinculado", SystemColors.Green) {
        item {
            Platter {
                Text("Un paso más para llamadas", style = MaterialTheme.typography.title3)
                Text(
                    // The phone lists the watch once, under the name it was paired with
                    // ("Galaxios"); that one entry also carries the call audio
                    "En tu iPhone, abre Ajustes → Bluetooth. El reloj que vinculaste (“Galaxios” o " +
                        "“${adapter?.name ?: "este reloj"}”) debe decir Conectado. Si no, tócalo.",
                    style = MaterialTheme.typography.caption1, color = MaterialTheme.colors.onSurfaceVariant
                )
            }
        }
        item { CapsuleButton("Listo", onClick = onConnected) }
    }

    WatchList("Vincular iPhone", SystemColors.Blue) {
        when (state) {
            State.ADVERTISING -> {
                item { Spinner(Modifier.padding(vertical = 6.dp)) }
                item {
                    Platter {
                        Text("En tu iPhone", style = MaterialTheme.typography.title3)
                        Text(
                            "1. Abre Ajustes\n2. Toca Bluetooth\n3. Toca Galaxios",
                            style = MaterialTheme.typography.body2, color = MaterialTheme.colors.onSurfaceVariant
                        )
                    }
                }
                item {
                    CapsuleButton("Cancelar", null) {
                        val machine = WatchBridgeService.stateMachine
                        WatchBridgeService.advertiser?.let { machine?.stopAdvertising(it) }
                    }
                }
            }
            State.CONNECTING, State.CONNECTED -> {
                item { Spinner(Modifier.padding(vertical = 10.dp)) }
                item { Text("Conectando…", style = MaterialTheme.typography.title3) }
                item { Footnote("Toca Enlazar en tu iPhone si lo pide") }
            }
            else -> {
                item { CapsuleButton("Iniciar vinculación", onClick = onStartAdvertising) }
                item {
                    Footnote(
                        when {
                            state == State.BLUETOOTH_OFF -> "Bluetooth está apagado. Enciéndelo primero."
                            advertiser == BleAdvertiser.State.FAILED ->
                                "No se pudo hacer visible. Apaga y enciende Bluetooth e intenta de nuevo."
                            else -> "Hace visible este reloj para tu iPhone"
                        }
                    )
                }
            }
        }
        if (paired.isNotEmpty()) {
            item { SectionHeader("Mis dispositivos") }
            items(paired) { device ->
                NavigationRow(device.name ?: "iPhone", R.drawable.ic_phone, SystemColors.Gray) {
                    onDeviceSelected(adapter.getRemoteDevice(device.address))
                }
            }
        }
    }
}
