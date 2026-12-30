package com.wgghana.djobs

import android.app.NotificationChannel
import android.app.NotificationManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // One channel for D-JOBS pushes (jobs, payments, updates): high importance, so
        // they slide down at the top of the screen, with the brand gold light.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("djobs", "D-JOBS", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Jobs, payments and app updates"
                enableLights(true)
                lightColor = Color.parseColor("#E3A72F")
                enableVibration(true)
            }
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
    }
}
