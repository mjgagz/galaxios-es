package com.watchbridge.ui.screens

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.material.Text
import com.watchbridge.R
import com.watchbridge.ancs.AncsConstants
import com.watchbridge.call.WatchCalls
import com.watchbridge.notification.AppNameResolver
import com.watchbridge.notification.NotificationIcons
import com.watchbridge.phone.PhoneLink
import com.watchbridge.phone.WatchCalendar
import com.watchbridge.phone.WatchContacts
import com.watchbridge.phone.WatchSettings
import kotlin.concurrent.thread
import com.watchbridge.settings.SettingsManager
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.SwitchRow
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import com.watchbridge.update.AppUpdater
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** The pages of Settings: short lists instead of one long one. */
private enum class Page(val title: String) { MAIN("Ajustes"), NOTIFICATIONS("Notificaciones"), APPS("Apps"), ALERTS("Alertas") }

@Composable
fun SettingsScreen(settings: SettingsManager) {
    var page by rememberSaveable { mutableStateOf(Page.MAIN) }
    BackHandler(page != Page.MAIN) { page = if (page == Page.APPS) Page.NOTIFICATIONS else Page.MAIN }
    // Every page starts at its top
    key(page) {
        when (page) {
            Page.MAIN -> MainSettings(settings) { page = it }
            Page.NOTIFICATIONS -> NotificationSettings(settings) { page = Page.APPS }
            Page.APPS -> AppSettings(settings)
            Page.ALERTS -> AlertSettings(settings)
        }
    }
}

@Composable
private fun MainSettings(settings: SettingsManager, onOpen: (Page) -> Unit) {
    val callsOnWatch by settings.callsOnWatch.collectAsState()
    val showPhoneInfo by settings.showPhoneInfo.collectAsState()
    val context = LocalContext.current
    // Turning "Calls on Watch" on needs the phone permissions first
    val callPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results -> settings.setCallsOnWatch(results.values.all { it }) }
    // The iPhone's contacts and calendar in the watch's own apps
    var contactsOn by remember { mutableStateOf(WatchContacts.isOn(context)) }
    var calendarOn by remember { mutableStateOf(WatchCalendar.isOn(context)) }
    var hidesIcon by remember { mutableStateOf(WatchSettings.hidesDisconnectedIcon(context)) }
    val contactsLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        contactsOn = results.values.all { it }
        if (contactsOn) thread { WatchContacts.setOn(context, true) }
    }
    val calendarLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        calendarOn = results.values.all { it }
        if (calendarOn) {
            WatchCalendar.setOn(context, true)
            PhoneLink.refreshAgenda()
        }
    }
    val updateState by AppUpdater.state.collectAsState()
    var canInstall by remember { mutableStateOf(AppUpdater.canInstallUpdates(context)) }
    var showAdbHint by remember { mutableStateOf(false) }
    val openInstallSettings = {
        if (!AppUpdater.openInstallPermissionSettings(context)) showAdbHint = true
    }

    // Check once when Settings opens, so an available update shows up right away
    LaunchedEffect(Unit) {
        if (AppUpdater.state.value == AppUpdater.State.Idle) AppUpdater.checkForUpdate(context)
    }
    // Back from the system "Install unknown apps" screen: refresh, and continue a waiting update
    LifecycleResumeEffect(Unit) {
        canInstall = AppUpdater.canInstallUpdates(context)
        val waiting = AppUpdater.state.value as? AppUpdater.State.NeedsInstallPermission
        if (waiting != null && canInstall) AppUpdater.downloadAndInstall(context, waiting.release)
        onPauseOrDispose { }
    }

    WatchList(Page.MAIN.title) {
        item {
            NavigationRow("Notificaciones", R.drawable.ic_notif_other, SystemColors.Red) { onOpen(Page.NOTIFICATIONS) }
        }
        item { NavigationRow("Alertas", R.drawable.ic_flash, SystemColors.Orange) { onOpen(Page.ALERTS) } }
        item {
            SwitchRow(
                "Llamadas en el reloj", callsOnWatch && WatchCalls.hasPermissions(context),
                "Habla desde el reloj usando el audio Bluetooth del iPhone"
            ) { enable ->
                if (enable && !WatchCalls.hasPermissions(context)) callPermissionLauncher.launch(WatchCalls.PERMISSIONS)
                else settings.setCallsOnWatch(enable)
            }
        }
        if (callsOnWatch) item {
            Footnote("Conecta el audio de llamadas una vez: en tu iPhone, Ajustes → Bluetooth → toca este reloj")
        }
        item {
            SwitchRow("iPhone en tarjeta", showPhoneInfo, "Su nombre y batería en la tarjeta de conexión") {
                settings.setShowPhoneInfo(it)
            }
        }
        if (WatchSettings.canWriteSecure(context)) item {
            SwitchRow("Ocultar “Sin teléfono”", hidesIcon, "Samsung lo muestra sin teléfono Android") { on ->
                hidesIcon = on
                WatchSettings.setHidesDisconnectedIcon(context, on)
            }
        }
        item {
            SwitchRow("Contactos en el reloj", contactsOn, "Tus contactos del iPhone en Contactos y Teléfono") { on ->
                if (on && !WatchContacts.isAllowed(context)) contactsLauncher.launch(WatchContacts.permissions)
                else {
                    contactsOn = on
                    thread { WatchContacts.setOn(context, on) }
                }
            }
        }
        item {
            SwitchRow("Calendario en el reloj", calendarOn, "Próximas dos semanas en el Calendario del reloj") { on ->
                if (on && !WatchCalendar.isAllowed(context)) calendarLauncher.launch(WatchCalendar.permissions)
                else {
                    calendarOn = on
                    thread { WatchCalendar.setOn(context, on) }
                    if (on) PhoneLink.refreshAgenda()
                }
            }
        }

        if (AppUpdater.ENABLED) {
            item { SectionHeader("Actualización") }
            item {
                UpdateRow(
                    updateState, remember { AppUpdater.installedVersion(context) },
                    onCheck = { AppUpdater.checkForUpdate(context) },
                    onInstall = { AppUpdater.downloadAndInstall(context, it) },
                    onAllowInstalls = openInstallSettings
                )
            }
            (updateState as? AppUpdater.State.Failed)?.let { failed -> item { Footnote(failed.message) } }
            if (!canInstall) item {
                NavigationRow(
                    "Permitir actualizaciones", R.drawable.ic_install_apps, SystemColors.Blue, "Para que Galaxios las instale",
                    onClick = openInstallSettings
                )
            }
            if (showAdbHint && !canInstall) item {
                Footnote(
                    "Este reloj no tiene pantalla para esto. Permítelo una vez desde una computadora:\n" +
                        AppUpdater.installPermissionAdbCommand(context)
                )
            }
        }
    }
}

@Composable
private fun AlertSettings(settings: SettingsManager) {
    val phoneBatteryAlert by settings.phoneBatteryAlert.collectAsState()
    val leftBehindAlert by settings.leftBehindAlert.collectAsState()
    val moveReminder by settings.moveReminder.collectAsState()
    val moveMin by settings.moveReminderMinutesFlow.collectAsState()
    WatchList(Page.ALERTS.title) {
        item {
            SwitchRow("Batería del iPhone", phoneBatteryAlert, "Aviso al bajar del 20%") {
                settings.setPhoneBatteryAlert(it)
            }
        }
        item {
            SwitchRow("iPhone olvidado", leftBehindAlert, "Cuando queda fuera de alcance") {
                settings.setLeftBehindAlert(it)
            }
        }
        item {
            SwitchRow("Aviso de sedentarismo", moveReminder, "Cada $moveMin min si no caminas (9:00–22:00)") {
                settings.setMoveReminder(it)
            }
        }
        item {
            val context = androidx.compose.ui.platform.LocalContext.current
            var morning by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(com.watchbridge.phone.Morning.isOn(context)) }
            SwitchRow("Resumen matutino", morning, "Clima, primer evento, sueño y versículo al despertar") {
                com.watchbridge.phone.Morning.setOn(context, it)
                morning = it
            }
        }
    }
}

private val CATEGORIES = listOf(
    AncsConstants.CATEGORY_INCOMING_CALL to "Llamadas entrantes",
    AncsConstants.CATEGORY_MISSED_CALL to "Llamadas perdidas",
    AncsConstants.CATEGORY_VOICEMAIL to "Buzón de voz",
    AncsConstants.CATEGORY_SOCIAL to "Social",
    AncsConstants.CATEGORY_SCHEDULE to "Agenda",
    AncsConstants.CATEGORY_EMAIL to "Correo",
    AncsConstants.CATEGORY_NEWS to "Noticias",
    AncsConstants.CATEGORY_HEALTH_AND_FITNESS to "Salud y deporte",
    AncsConstants.CATEGORY_BUSINESS_AND_FINANCE to "Negocios y finanzas",
    AncsConstants.CATEGORY_LOCATION to "Ubicación",
    AncsConstants.CATEGORY_ENTERTAINMENT to "Entretenimiento",
    AncsConstants.CATEGORY_OTHER to "Otros"
)

@Composable
private fun NotificationSettings(settings: SettingsManager, onApps: () -> Unit) {
    val vibration by settings.vibrationEnabled.collectAsState()
    val respectDnd by settings.respectDnd.collectAsState()
    val showPreExisting by settings.showPreExisting.collectAsState()
    val showSilent by settings.showSilent.collectAsState()
    val muted by settings.mutedApps.collectAsState()
    val categories = settings.getAllCategoryFilters()
    WatchList(Page.NOTIFICATIONS.title) {
        item {
            NavigationRow(
                "Apps", R.drawable.ic_install_apps, SystemColors.Blue,
                if (muted.isEmpty()) "Todas activas" else "${muted.size} silenciadas", onApps
            )
        }
        item {
            SwitchRow("Vibración", vibration, "Las llamadas siempre vibran") { settings.setVibrationEnabled(it) }
        }
        item {
            SwitchRow("Respetar No molestar", respectDnd, "Solo suenan llamadas; el resto queda en silencio") { settings.setRespectDnd(it) }
        }
        item {
            SwitchRow("Mostrar silenciosas", showSilent, "Silenciadas en el iPhone; sin vibración") { settings.setShowSilent(it) }
        }
        item {
            SwitchRow("Mostrar anteriores", showPreExisting, "Todas las del iPhone, no solo las nuevas") {
                settings.setShowPreExisting(it)
            }
        }
        item { SectionHeader("Categorías") }
        items(CATEGORIES) { (category, name) ->
            SwitchRow(name, categories[category] ?: true, icon = NotificationIcons.iconForCategory(category)) {
                settings.setCategoryEnabled(category, it)
            }
        }
    }
}

/** One switch per iPhone app that has sent something, as in the Watch app's "Mirror iPhone Alerts From". */
@Composable
private fun AppSettings(settings: SettingsManager) {
    val context = LocalContext.current
    val muted by settings.mutedApps.collectAsState()
    val apps = remember { AppNameResolver.knownApps(context) }
    WatchList(Page.APPS.title) {
        if (apps.isEmpty()) item { Footnote("Cada app aparecerá aquí tras su primera notificación.") }
        items(apps) { (id, name) ->
            SwitchRow(name, id !in muted) { settings.setAppMuted(id, !it) }
        }
    }
}

@Composable
private fun UpdateRow(
    state: AppUpdater.State,
    installedVersion: String,
    onCheck: () -> Unit,
    onInstall: (AppUpdater.Release) -> Unit,
    onAllowInstalls: () -> Unit
) {
    // label, detail, and what tapping does (null = busy, not tappable)
    val (label, detail, onClick) = when (state) {
        AppUpdater.State.Idle -> Triple("Buscar actualizaciones", "Versión $installedVersion", onCheck)
        AppUpdater.State.Checking -> Triple("Buscando…", "Versión $installedVersion", null)
        is AppUpdater.State.UpToDate -> Triple("Al día", "Versión $installedVersion", onCheck)
        is AppUpdater.State.Available -> Triple(
            "Actualizar a ${state.release.version}",
            "${formatMegabytes(state.release.apkSizeBytes)} · toca para instalar",
            { onInstall(state.release) }
        )
        is AppUpdater.State.Downloading -> Triple(
            "Descargando ${(state.progress * 100).roundToInt()}%", "Versión ${state.release.version}", null
        )
        AppUpdater.State.Installing -> Triple("Instalando…", "Confirma en la siguiente pantalla", null)
        is AppUpdater.State.NeedsInstallPermission ->
            Triple("Permitir actualizaciones", "Luego continúa la instalación", onAllowInstalls)
        is AppUpdater.State.Failed -> Triple(
            "Error al actualizar", "Toca para reintentar",
            state.release?.let { release -> { onInstall(release) } } ?: onCheck
        )
    }
    NavigationRow(
        label, R.drawable.ic_system_update,
        if (state is AppUpdater.State.Available) SystemColors.Green else SystemColors.Gray, detail
    ) { onClick?.invoke() }
}

private fun formatMegabytes(bytes: Long): String =
    if (bytes > 0) "%.1f MB".format(bytes / 1_048_576f) else "Tamaño desconocido"
