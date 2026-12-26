package com.watchbridge.ui.screens

import android.Manifest
import android.content.ClipboardManager
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.MediaStore
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.watchbridge.R
import com.watchbridge.phone.PhoneLink
import com.watchbridge.phone.Sharing
import com.watchbridge.ui.components.CapsuleButton
import com.watchbridge.ui.components.Footnote
import com.watchbridge.ui.components.NavigationRow
import com.watchbridge.ui.components.SectionHeader
import com.watchbridge.ui.components.WatchList
import com.watchbridge.ui.theme.SystemColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Sends the watch's clipboard, screenshots and recordings to the iPhone, through its Galaxios
 * app. What comes from the iPhone arrives by itself: text on the clipboard, photos in Gallery.
 */
@Composable
fun ShareScreen() {
    val context = LocalContext.current
    val connected by PhoneLink.connected.collectAsState()
    val scope = rememberCoroutineScope()
    var status by remember { mutableStateOf<String?>(null) }
    var files by remember { mutableStateOf<List<WatchFile>>(emptyList()) }
    var allowed by remember { mutableStateOf(canReadMedia(context)) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        allowed = canReadMedia(context)
    }

    LaunchedEffect(allowed) {
        if (allowed) files = withContext(Dispatchers.IO) { recentFiles(context) }
    }

    WatchList("Compartir", SystemColors.Indigo) {
        if (!connected) item { Footnote("Abre Galaxios en el iPhone para compartir.", SystemColors.Orange) }
        item {
            CapsuleButton("Enviar portapapeles", icon = R.drawable.ic_phone, enabled = connected) {
                val text = context.getSystemService(ClipboardManager::class.java).primaryClip
                    ?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString()
                status = when {
                    text.isNullOrBlank() -> "No hay nada copiado en el reloj."
                    PhoneLink.sendText(text) -> "Copiado en el portapapeles del iPhone."
                    else -> "La app del iPhone no está conectada."
                }
            }
        }
        status?.let { item { Footnote(it) } }

        item { SectionHeader("En este reloj") }
        if (!allowed) item {
            CapsuleButton("Ver capturas y grabaciones", color = null) {
                permission.launch(arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_AUDIO))
            }
        } else if (files.isEmpty()) {
            item { Footnote("Aún no hay capturas ni grabaciones.") }
        }
        files.forEach { file ->
            item {
                NavigationRow(
                    file.name, if (file.isImage) R.drawable.ic_camera else R.drawable.ic_music_note,
                    if (file.isImage) SystemColors.Blue else SystemColors.Red,
                    detail = "%.1f MB · Enviar al iPhone".format(file.size / 1_048_576f)
                ) {
                    if (!connected) {
                        status = "La app del iPhone no está conectada."
                        return@NavigationRow
                    }
                    if (file.size > Sharing.LARGEST_FILE) {
                        status = "${file.name} es muy grande para Bluetooth (máx. 16 MB)."
                        return@NavigationRow
                    }
                    status = "Enviando ${file.name}…"
                    scope.launch {
                        val bytes = withContext(Dispatchers.IO) {
                            runCatching { context.contentResolver.openInputStream(file.uri)?.use { it.readBytes() } }.getOrNull()
                        }
                        status = when {
                            bytes == null -> "No se pudo abrir ${file.name}."
                            PhoneLink.sendFile(file.name, file.type, bytes) ->
                                if (file.isImage) "Enviado. Está en Fotos del iPhone." else "Enviado. Está en Archivos del iPhone."
                            else -> "Se detuvo el envío. Intenta cerca del iPhone."
                        }
                    }
                }
            }
        }
        item { Footnote("Desde el iPhone, usa Compartir con reloj en Galaxios o los atajos de Enviar al reloj.") }
    }
}

private class WatchFile(val uri: Uri, val name: String, val type: String, val size: Long) {
    val isImage get() = type.startsWith("image/")
}

private fun canReadMedia(context: Context) = listOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_AUDIO)
    .all { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

/** The newest screenshots and recordings, together. */
private fun recentFiles(context: Context): List<WatchFile> {
    fun query(collection: Uri): List<Pair<Long, WatchFile>> = runCatching {
        context.contentResolver.query(
            collection,
            arrayOf(
                MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.MIME_TYPE,
                MediaStore.MediaColumns.SIZE, MediaStore.MediaColumns.DATE_ADDED
            ),
            null, null, "${MediaStore.MediaColumns.DATE_ADDED} DESC"
        )?.use { c ->
            buildList {
                while (c.moveToNext() && size < MAX_FILES) {
                    val uri = ContentUris.withAppendedId(collection, c.getLong(0))
                    add(c.getLong(4) to WatchFile(uri, c.getString(1) ?: "Archivo", c.getString(2) ?: "", c.getLong(3)))
                }
            }
        }.orEmpty()
    }.getOrDefault(emptyList())
    return (query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI) + query(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI))
        .sortedByDescending { it.first }.take(MAX_FILES).map { it.second }
}

private const val MAX_FILES = 15
