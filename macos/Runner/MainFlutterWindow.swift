import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let versionChannel = FlutterMethodChannel(
      name: "app.komodo_go/app_version",
      binaryMessenger: flutterViewController.engine.binaryMessenger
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

    super.awakeFromNib()
  }
}
