package com.permishield.permishield

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val channelName = "com.permishield.permishield/scanner"
    private val eventChannelName = "com.permishield.permishield/install_events"
    private val notifRequestCode = 9001

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pendingScannedPackage: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val pkg = intent.getStringExtra(InstallMonitorService.EXTRA_SCANNED_PACKAGE)
        if (!pkg.isNullOrBlank()) {
            pendingScannedPackage = pkg
            mainHandler.post { eventSink?.success(pkg) }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        pendingScannedPackage = intent?.getStringExtra(InstallMonitorService.EXTRA_SCANNED_PACKAGE)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    InstallMonitorService.onPackageInstalledCallback = { pkg ->
                        mainHandler.post { eventSink?.success(pkg) }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    InstallMonitorService.onPackageInstalledCallback = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceInfo" -> {
                    result.success(
                        mapOf(
                            "brand" to Build.MANUFACTURER.replaceFirstChar { it.uppercase() },
                            "model" to Build.MODEL,
                            "androidVersion" to Build.VERSION.RELEASE,
                            "sdkInt" to Build.VERSION.SDK_INT
                        )
                    )
                }

                "getInstalledApps" -> {
                    val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                    executor.execute {
                        val apps = fetchInstalledApps(includeSystem)
                        mainHandler.post { result.success(apps) }
                    }
                }

                "getAppByPackage" -> {
                    val pkg = call.argument<String>("packageName")
                    if (pkg.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val info = fetchSingleApp(pkg)
                        mainHandler.post { result.success(info) }
                    }
                }

                "consumePendingScannedPackage" -> {
                    val pkg = pendingScannedPackage
                    pendingScannedPackage = null
                    result.success(pkg)
                }

                "getAutoScanStatus" -> {
                    result.success(buildAutoScanStatus())
                }

                "setAutoScanConsentAndEnabled" -> {
                    val consent = call.argument<Boolean>("consentGranted") ?: false
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val prefs = getSharedPreferences(InstallMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
                    prefs.edit()
                        .putBoolean(InstallMonitorService.KEY_CONSENT, consent)
                        .putBoolean(InstallMonitorService.KEY_ENABLED, consent && enabled)
                        .apply()

                    val serviceIntent = Intent(this, InstallMonitorService::class.java)
                    if (consent && enabled) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(serviceIntent)
                        } else {
                            startService(serviceIntent)
                        }
                    } else {
                        stopService(serviceIntent)
                    }
                    result.success(buildAutoScanStatus())
                }

                "requestOverlayPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        startActivity(intent)
                    }
                    result.success(true)
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                notifRequestCode
                            )
                        }
                    }
                    result.success(true)
                }

                "openAppSettings" -> {
                    val pkg = call.argument<String>("packageName")
                    if (!pkg.isNullOrBlank()) {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.parse("package:$pkg")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun buildAutoScanStatus(): Map<String, Any> {
        val prefs = getSharedPreferences(InstallMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val consent = prefs.getBoolean(InstallMonitorService.KEY_CONSENT, false)
        val enabled = prefs.getBoolean(InstallMonitorService.KEY_ENABLED, false)
        val canOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
        val hasNotif = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
        return mapOf(
            "consentGranted" to consent,
            "enabled" to (consent && enabled),
            "canDrawOverlays" to canOverlay,
            "hasNotificationPermission" to hasNotif
        )
    }

    private fun fetchInstalledApps(includeSystem: Boolean): List<Map<String, Any?>> {
        val pm = packageManager
        val flags = PackageManager.GET_PERMISSIONS
        val packages: List<PackageInfo> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(flags)
        }

        val list = ArrayList<Map<String, Any?>>(packages.size)
        for (pkgInfo in packages) {
            val appInfo = pkgInfo.applicationInfo ?: continue
            val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            if (!includeSystem && isSystem) continue
            if (pkgInfo.packageName == packageName) continue
            list.add(packageInfoToMap(pm, pkgInfo, isSystem))
        }
        return list
    }

    private fun fetchSingleApp(pkgName: String): Map<String, Any?>? {
        val pm = packageManager
        val flags = PackageManager.GET_PERMISSIONS
        return try {
            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(pkgName, PackageManager.PackageInfoFlags.of(flags.toLong()))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(pkgName, flags)
            }
            val appInfo = pkgInfo.applicationInfo
            val isSystem = appInfo != null && (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            packageInfoToMap(pm, pkgInfo, isSystem)
        } catch (_: Exception) {
            null
        }
    }

    private fun packageInfoToMap(
        pm: PackageManager,
        pkgInfo: PackageInfo,
        isSystem: Boolean
    ): Map<String, Any?> {
        val appInfo = pkgInfo.applicationInfo
        val label = appInfo?.loadLabel(pm)?.toString() ?: pkgInfo.packageName
        val perms = pkgInfo.requestedPermissions?.toList() ?: emptyList()
        val iconBytes = appInfo?.let { drawableToPngBytes(it.loadIcon(pm)) }

        return mapOf(
            "appName" to label,
            "packageName" to pkgInfo.packageName,
            "versionName" to (pkgInfo.versionName ?: "1.0"),
            "isSystemApp" to isSystem,
            "installedTime" to pkgInfo.firstInstallTime,
            "updatedTime" to pkgInfo.lastUpdateTime,
            "permissions" to perms,
            "iconBytes" to iconBytes
        )
    }

    private fun drawableToPngBytes(drawable: Drawable): ByteArray? {
        return try {
            val size = 128
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
            } else {
                val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                bmp
            }
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 90, stream)
            stream.toByteArray()
        } catch (_: Exception) {
            null
        }
    }
}
