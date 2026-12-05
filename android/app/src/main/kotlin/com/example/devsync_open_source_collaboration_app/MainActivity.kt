package com.example.devsync_open_source_collaboration_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createDefaultFcmChannel()
    }

    /// Android 8+ drops FCM display notifications without a channel.
    private fun createDefaultFcmChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            DEFAULT_FCM_CHANNEL_ID,
            "DevSync alerts",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Collaboration requests and project updates"
        }
        val manager = getSystemService(NotificationManager::class.java)
        manager?.createNotificationChannel(channel)
    }

    companion object {
        const val DEFAULT_FCM_CHANNEL_ID = "devsync_alerts"
    }
}
