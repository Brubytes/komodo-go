import Flutter
import UIKit

/// Picks up the links of the widgets. Flutter's own deep linking stays off: a
/// widget can belong to another connection than the one that is open.
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    connectionOptions.urlContexts.first.map { WidgetBridge.shared.open($0.url) }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    URLContexts.first.map { WidgetBridge.shared.open($0.url) }
  }
}
