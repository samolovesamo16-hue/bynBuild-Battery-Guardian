package com.batteryguardian.app
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.provider.Settings
import android.app.usage.UsageStatsManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity:FlutterActivity(){
 private val channel="battery_guardian/native"
 private val prefs by lazy{getSharedPreferences("battery_guardian_settings",Context.MODE_PRIVATE)}
 override fun configureFlutterEngine(engine:FlutterEngine){
  super.configureFlutterEngine(engine)
  MethodChannel(engine.dartExecutor.binaryMessenger,channel).setMethodCallHandler{call,result->
   try{when(call.method){
    "getBatteryInfo"->result.success(batteryInfo())
    "getUsageStats"->result.success(usageStats())
    "getLaunchableApps"->result.success(launchableApps())
    "getSelectedApps"->result.success(prefs.getStringSet("selected_apps",emptySet())?.toList()?: emptyList<String>())
    "saveSelectedApps"->{val p=call.argument<List<String>>("packages")?: emptyList();prefs.edit().putStringSet("selected_apps",p.toSet()).apply();result.success(null)}
    "openUsageSettings"->{startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS));result.success(null)}
    "openBatterySettings"->{startActivity(Intent(Settings.ACTION_BATTERY_SAVER_SETTINGS));result.success(null)}
    "openPowerSettings"->{startActivity(Intent(Settings.ACTION_SETTINGS));result.success(null)}
    "openAppDetails"->{val p=call.argument<String>("packageName");if(p.isNullOrBlank())result.error("INVALID_PACKAGE","Invalid package",null) else{startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:$p")));result.success(null)}}
    else->result.notImplemented()
   }}catch(e:Exception){result.error("NATIVE_ERROR",e.localizedMessage,null)}
  }
 }
 private fun batteryInfo():Map<String,Any>{
  val i=registerReceiver(null,android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED))
  val level=i?.getIntExtra(BatteryManager.EXTRA_LEVEL,0)?:0
  val scale=i?.getIntExtra(BatteryManager.EXTRA_SCALE,100)?:100
  val status=i?.getIntExtra(BatteryManager.EXTRA_STATUS,-1)?:-1
  return mapOf("level" to if(scale>0)level*100/scale else level,
   "temperature" to (i?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE,0)?:0),
   "voltage" to (i?.getIntExtra(BatteryManager.EXTRA_VOLTAGE,0)?:0),
   "charging" to (status==BatteryManager.BATTERY_STATUS_CHARGING||status==BatteryManager.BATTERY_STATUS_FULL))
 }
 private fun launchableApps():List<Map<String,String>>{
  val intent=Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
  val rows=if(Build.VERSION.SDK_INT>=33)packageManager.queryIntentActivities(intent,android.content.pm.PackageManager.ResolveInfoFlags.of(0))
   else @Suppress("DEPRECATION") packageManager.queryIntentActivities(intent,0)
  return rows.mapNotNull{r->val p=r.activityInfo?.packageName?:return@mapNotNull null
   if(p==packageName)null else mapOf("packageName" to p,"label" to r.loadLabel(packageManager).toString())}
   .distinctBy{it["packageName"]}.sortedBy{it["label"]?.lowercase()}
 }
 private fun hasUsageAccess():Boolean{
  val ops=getSystemService(Context.APP_OPS_SERVICE) as android.app.AppOpsManager
  val mode=if(Build.VERSION.SDK_INT>=Build.VERSION_CODES.Q)ops.unsafeCheckOpNoThrow("android:get_usage_stats",android.os.Process.myUid(),packageName)
   else @Suppress("DEPRECATION") ops.checkOpNoThrow("android:get_usage_stats",android.os.Process.myUid(),packageName)
  return mode==android.app.AppOpsManager.MODE_ALLOWED
 }
 private fun usageStats():List<Map<String,Any>>{
  if(!hasUsageAccess())return emptyList()
  val usm=getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
  val end=System.currentTimeMillis()
  val rows=usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY,end-86400000L,end)?:return emptyList()
  return rows.filter{it.totalTimeInForeground>0&&it.packageName!=packageName}.groupBy{it.packageName}.map{(p,list)->
   val total=list.sumOf{it.totalTimeInForeground}
   val label=try{@Suppress("DEPRECATION") packageManager.getApplicationLabel(packageManager.getApplicationInfo(p,0)).toString()}catch(_:Exception){p}
   mapOf("packageName" to p,"label" to label,"minutes" to (total/60000L).toInt())
  }.sortedByDescending{it["minutes"] as Int}.take(30)
 }
}