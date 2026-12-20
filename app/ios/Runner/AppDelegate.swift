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
    // „initial“: den zuletzt geteilten Link abholen (und dabei löschen)
    channel.setMethodCallHandler { call, result in
      guard call.method == "initial" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let defaults = UserDefaults(suiteName: AppDelegate.group)
      let text = defaults?.string(forKey: "sharedText")
      defaults?.removeObject(forKey: "sharedText")
      result(text)
    }
    shareChannel = channel
  }
}
