package org.notium.notium

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var windowChannel: MethodChannel? = null

    /** La fenêtre a-t-elle déjà été active depuis l'ouverture ? */
    private var windowWasFocused = false

    /**
     * Android ignore le clavier demandé avant que la fenêtre soit active, ce
     * que fait l'éditeur après un démarrage à froid (bug du 31/12/2026).
     * WindowFocus (lib/app/window_focus.dart) lui permet de le redemander.
     * Une seule fois : ensuite, un clavier refermé reste refermé.
     */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || windowWasFocused) return
        windowWasFocused = true
        windowChannel?.invokeMethod("focused", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        windowChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WINDOW_CHANNEL)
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
        // (S13), appelés par AndroidDeviceInfo (lib/app/device_info.dart) ;
        // écran et micro gardés pendant un vocal (bug du 25/12/2026), appelé par
        // AndroidVoiceRecorder (lib/app/voice_device.dart).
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
                    "voiceRecording" -> {
                        val state = call.argument<String>("state")
                        val screenOn = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (state == "recording") {
                            window.addFlags(screenOn)
                        } else {
                            window.clearFlags(screenOn)
                        }
                        val service = Intent(this, VoiceRecordingService::class.java)
                        try {
                            if (state == "stopped") {
                                stopService(service)
                            } else {
                                // L'application est à l'écran : startService
                                // suffit, le service passe lui-même au premier plan.
                                service.putExtra("text", call.argument<String>("text"))
                                startService(service)
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("voice", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private companion object {
        const val SHARE_CHANNEL = "org.notium.notium/share"
        const val DEVICE_CHANNEL = "org.notium.notium/device"
        const val WINDOW_CHANNEL = "org.notium.notium/window"
    }
}
