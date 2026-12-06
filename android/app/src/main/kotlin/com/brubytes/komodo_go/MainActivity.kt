package com.brubytes.komodo_go

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.komodo_go/app_version")
      .setMethodCallHandler { call, result ->
        if (call.method != "getVersion") {
          result.notImplemented()
          return@setMethodCallHandler
        }
        val info = packageManager.getPackageInfo(packageName, 0)
        val buildNumber =
          if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toString()
          } else {
            @Suppress("DEPRECATION")
            info.versionCode.toString()
          }
        result.success(
          mapOf(
            "version" to (info.versionName ?: ""),
            "buildNumber" to buildNumber,
          ),
        )
      }
  }
}
