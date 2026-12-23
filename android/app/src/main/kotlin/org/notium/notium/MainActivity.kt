package org.notium.notium

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Partage natif du PDF d'une note (demande du 19/12/2026), appelé par
        // AndroidNoteSharing (lib/app/note_sharing.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "sharePdf") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("share", "path manquant", null)
                    return@setMethodCallHandler
                }
                try {
                    val uri = FileProvider.getUriForFile(
                        this,
                        "$packageName.share",
                        File(path),
                    )
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "application/pdf"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri(null, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(send, call.argument<String>("title")))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("share", e.message, null)
                }
            }
        // Pages web et nom de l'appareil pour l'assistant de synchronisation
        // (S13), appelés par AndroidDeviceInfo (lib/app/device_info.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openPage" -> {
                        val page = Uri.parse(call.argument<String>("url") ?: "")
                        if (page.scheme != "https") {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, page))
                            result.success(true)
                        } catch (e: Exception) {
                            // Aucun navigateur : l'adresse reste affichée.
                            result.success(false)
                        }
                    }
                    "deviceName" -> result.success(
                        Settings.Global.getString(contentResolver, "device_name")
                            ?.takeIf { it.isNotBlank() } ?: Build.MODEL,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private companion object {
        const val SHARE_CHANNEL = "org.notium.notium/share"
        const val DEVICE_CHANNEL = "org.notium.notium/device"
    }
}
