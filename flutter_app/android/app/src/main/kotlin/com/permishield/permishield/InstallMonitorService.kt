package com.permishield.permishield

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import androidx.core.app.NotificationCompat

class InstallMonitorService : Service() {

    companion object {
        const val PREFS_NAME = "permishield_prefs"
        const val KEY_CONSENT = "auto_scan_consent_granted"
        const val KEY_ENABLED = "auto_scan_enabled"
        const val CHANNEL_GUARD_ID = "permishield_guard_channel"
        const val CHANNEL_ALERT_ID = "permishield_alert_channel"
        const val GUARD_NOTIFICATION_ID = 4101
        const val EXTRA_SCANNED_PACKAGE = "newly_installed_package"

        @Volatile
        var onPackageInstalledCallback: ((String) -> Unit)? = null
    }

    private var packageReceiver: BroadcastReceiver? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannels()
        registerInstallReceiver()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val consent = prefs.getBoolean(KEY_CONSENT, false)
        val enabled = prefs.getBoolean(KEY_ENABLED, false)

        if (!consent || !enabled) {
            stopSelf()
            return START_NOT_STICKY
        }

        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pendingOpen = PendingIntent.getActivity(
            this,
            0,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_GUARD_ID)
            .setContentTitle("PermiShield Install Guard Active")
            .setContentText("Monitoring new app installs locally with offline ML.")
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pendingOpen)
            .build()

        startForeground(GUARD_NOTIFICATION_ID, notification)
        return START_STICKY
    }

    private fun registerInstallReceiver() {
        if (packageReceiver != null) return
        packageReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent?) {
                if (intent?.action != Intent.ACTION_PACKAGE_ADDED) return
                val replacing = intent.getBooleanExtra(Intent.EXTRA_REPLACING, false)
                if (replacing) return

                val pkgName = intent.data?.schemeSpecificPart ?: return
                if (pkgName == context.packageName) return

                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val consent = prefs.getBoolean(KEY_CONSENT, false)
                val enabled = prefs.getBoolean(KEY_ENABLED, false)
                if (!consent || !enabled) return

                handleNewlyInstalledPackage(context, pkgName)
            }
        }

        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addDataScheme("package")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(packageReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(packageReceiver, filter)
        }
    }

    private fun handleNewlyInstalledPackage(context: Context, pkgName: String) {
        onPackageInstalledCallback?.invoke(pkgName)

        val scanIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            putExtra(EXTRA_SCANNED_PACKAGE, pkgName)
        }

        // Only auto-pop over other apps if user has both consented AND granted SYSTEM_ALERT_WINDOW
        val canOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
        if (canOverlay) {
            try {
                context.startActivity(scanIntent)
            } catch (_: Exception) {
                // Fallback to notification below
            }
        }

        val pendingScan = PendingIntent.getActivity(
            context,
            pkgName.hashCode(),
            scanIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val alert = NotificationCompat.Builder(context, CHANNEL_ALERT_ID)
            .setContentTitle("New App Installed: Scan Ready")
            .setContentText("Tap to inspect $pkgName permissions & malware risk.")
            .setSmallIcon(android.R.drawable.stat_sys_warning)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingScan)
            .setFullScreenIntent(pendingScan, canOverlay)
            .build()

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(pkgName.hashCode(), alert)
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val guardChannel = NotificationChannel(
                CHANNEL_GUARD_ID,
                "Install Guard Status",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Persistent status when real-time install scanning is enabled."
            }
            val alertChannel = NotificationChannel(
                CHANNEL_ALERT_ID,
                "New App Scan Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Prompts to scan newly installed apps."
            }
            nm.createNotificationChannel(guardChannel)
            nm.createNotificationChannel(alertChannel)
        }
    }

    override fun onDestroy() {
        packageReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        packageReceiver = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
