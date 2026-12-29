import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    VerticalBarBridge.register(messenger: messenger)
    WidgetBridge.shared.register(messenger: messenger)
    let versionChannel = FlutterMethodChannel(
      name: "app.komodo_go/app_version",
      binaryMessenger: messenger
    )
    versionChannel.setMethodCallHandler { call, result in
      guard call.method == "getVersion" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let info = Bundle.main.infoDictionary
      let version = info?["CFBundleShortVersionString"] as? String ?? ""
      let buildNumber = info?["CFBundleVersion"] as? String ?? ""
      result(["version": version, "buildNumber": buildNumber])
    }
  }
}
