package org.notium.notium

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.IBinder

/// Service de premier plan qui accompagne un enregistrement vocal (bug du
/// 25/12/2026). Sans lui, Android coupe le micro dès que l'écran s'éteint ou
/// qu'une autre application s'ouvre. Il n'enregistre rien lui-même :
/// MainActivity le démarre et l'arrête.
class VoiceRecordingService : Service() {
    private var focus: AudioFocusRequest? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // L'enregistrement en Opus n'existe qu'à partir d'Android 10.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            val notification = notification(intent?.getStringExtra("text") ?: "")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            pauseOtherSounds()
        } catch (e: Exception) {
            // Refusé par Android : l'enregistrement continue sans le service.
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        }
        super.onDestroy()
    }

    /// Met en pause la musique du téléphone au début du vocal. Perdre ensuite
    /// la priorité du son n'arrête pas l'enregistrement.
    private fun pauseOtherSounds() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || focus != null) return
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setOnAudioFocusChangeListener { }
            .build()
        getSystemService(AudioManager::class.java).requestAudioFocus(request)
        focus = request
    }

    private fun notification(text: String): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, text, NotificationManager.IMPORTANCE_LOW),
            )
        }
        // Toucher la notification revient à Notium.
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(text)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    private companion object {
        const val CHANNEL_ID = "voice"
        const val NOTIFICATION_ID = 1
    }
}
