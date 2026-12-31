package com.brubytes.komodo_go

import android.content.Intent
import android.os.Build
import com.brubytes.komodo_go.widgets.WidgetBridge
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
  private var widgets: WidgetBridge? = null

  /** A widget was tapped while the app was open. */
  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    widgets?.open(intent)
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    widgets =
      WidgetBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger).also {
        it.open(intent)
      }
    UserCertificates.register(flutterEngine.dartExecutor.binaryMessenger)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.komodo_go/device_timezone")
      .setMethodCallHandler { call, result ->
        if (call.method == "getTimezone") {
          result.success(TimeZone.getDefault().id)
        } else {
          result.notImplemented()
        }
      }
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
