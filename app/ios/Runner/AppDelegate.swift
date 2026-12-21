import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Gemeinsamer Speicher mit der Teilen-Erweiterung
  private static let group = "group.de.retropeter.codexculinarium"
  private var shareChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CulinariumShare") else { return }
    let channel = FlutterMethodChannel(name: "culinarium/share", binaryMessenger: registrar.messenger())
    // „pending“: alle geteilten Links abholen (und dabei aus der Warteliste nehmen)
    channel.setMethodCallHandler { call, result in
      guard call.method == "pending" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(AppDelegate.takeShared())
    }
    shareChannel = channel
  }

  /// Warteliste der Teilen-Erweiterung leeren; „sharedText“ stammt aus Fassungen bis 1.0.5
  private static func takeShared() -> [String] {
    guard let defaults = UserDefaults(suiteName: group) else { return [] }
    var links = defaults.stringArray(forKey: "sharedQueue") ?? []
    if let old = defaults.string(forKey: "sharedText") { links.insert(old, at: 0) }
    defaults.removeObject(forKey: "sharedQueue")
    defaults.removeObject(forKey: "sharedText")
    return links
  }
}
