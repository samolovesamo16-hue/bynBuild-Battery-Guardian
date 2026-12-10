package com.batteryguardian.app

import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channel = "battery_guardian/native"
    private val prefs by lazy {
        getSharedPreferences("battery_guardian_settings", Context.MODE_PRIVATE)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getBatteryInfo" -> result.success(getBatteryInfo())
                        "getUsageStats" -> result.success(getUsageStats())
                        "getLaunchableApps" -> result.success(getLaunchableApps())
                        "getSelectedApps" -> result.success(
                            prefs.getStringSet("selected_apps", emptySet())?.toList()
                                ?: emptyList<String>()
                        )
                        "saveSelectedApps" -> {
                            val packages = call.argument<List<String>>("packages") ?: emptyList()
                            prefs.edit().putStringSet("selected_apps", packages.toSet()).apply()
                            result.success(null)
                        }
                        "openUsageSettings" -> {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                            result.success(null)
                        }
                        "openBatterySettings" -> {
                            startActivity(Intent(Settings.ACTION_BATTERY_SAVER_SETTINGS))
                            result.success(null)
                        }
                        "openPowerSettings" -> {
                            startActivity(Intent(Settings.ACTION_SETTINGS))
                            result.success(null)
                        }
                        "openAppDetails" -> {
                            val packageName = call.argument<String>("packageName")
                            if (packageName.isNullOrBlank()) {
                                result.error("INVALID_PACKAGE", "اسم التطبيق غير صالح", null)
                            } else {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                                result.success(null)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("NATIVE_ERROR", error.localizedMessage, null)
                }
            }
    }

    private fun getBatteryInfo(): Map<String, Any> {
        val batteryIntent = registerReceiver(
            null,
            android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED)
        )
        val level = batteryIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) ?: 0
        val scale = batteryIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val status = batteryIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL

        return mapOf(
            "level" to if (scale > 0) level * 100 / scale else level,
            "temperature" to (batteryIntent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0),
            "voltage" to (batteryIntent?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) ?: 0),
            "charging" to charging
        )
    }

    private fun getLaunchableApps(): List<Map<String, String>> {
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val activities = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(
                launcherIntent,
                PackageManager.ResolveInfoFlags.of(0)
            )
        } else {
            queryLauncherActivitiesLegacy(launcherIntent)
        }

        return activities.mapNotNull { info ->
            val appPackage = info.activityInfo?.packageName ?: return@mapNotNull null
            if (appPackage == packageName) return@mapNotNull null
            mapOf(
                "packageName" to appPackage,
                "label" to (info.loadLabel(packageManager)?.toString() ?: appPackage)
            )
        }.distinctBy { it["packageName"] }
            .sortedBy { it["label"]?.lowercase() }
    }

    @Suppress("DEPRECATION")
    private fun queryLauncherActivitiesLegacy(intent: Intent) =
        packageManager.queryIntentActivities(intent, 0)

    private fun hasUsageAccess(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            checkUsageAccessLegacy(appOps)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    @Suppress("DEPRECATION")
    private fun checkUsageAccessLegacy(appOps: AppOpsManager) =
        appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)

    private fun getUsageStats(): List<Map<String, Any>> {
        if (!hasUsageAccess()) return emptyList()

        val usageManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val records = usageManager.queryUsageStats(
            UsageStatsManager.INTERVAL_DAILY,
            endTime - 24 * 60 * 60 * 1000L,
            endTime
        ) ?: return emptyList()

        return records
            .filter { it.totalTimeInForeground > 0 && it.packageName != packageName }
            .groupBy { it.packageName }
            .map { (appPackage, entries) ->
                val totalTime = entries.sumOf { it.totalTimeInForeground }
                val label = try {
                    @Suppress("DEPRECATION")
                    packageManager.getApplicationLabel(
                        packageManager.getApplicationInfo(appPackage, 0)
                    ).toString()
                } catch (_: Exception) {
                    appPackage
                }
                mapOf(
                    "packageName" to appPackage,
                    "label" to label,
                    "minutes" to (totalTime / 60000L).toInt()
                )
            }
            .sortedByDescending { it["minutes"] as Int }
            .take(30)
    }
}
