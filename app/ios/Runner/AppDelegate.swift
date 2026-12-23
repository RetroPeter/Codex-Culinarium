import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Gemeinsamer Speicher mit der Teilen-Erweiterung
  private static let group = "group.de.retropeter.codexculinarium"
  private var shareChannel: FlutterMethodChannel?
  private var ocrChannel: FlutterMethodChannel?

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

    let ocr = FlutterMethodChannel(name: "culinarium/ocr", binaryMessenger: registrar.messenger())
    ocr.setMethodCallHandler { call, result in
      guard call.method == "read", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let page = Ocr.read(path)
        DispatchQueue.main.async {
          result(page ?? FlutterError(code: "ocr_failed", message: nil, details: nil))
        }
      }
    }
    ocrChannel = ocr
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

/// Liest Text auf einem Foto mit der Texterkennung von iOS, vollständig auf dem Gerät.
private enum Ocr {
  static func read(_ path: String) -> [String: Any]? {
    guard let photo = UIImage(contentsOfFile: path), photo.size.width > 0 else { return nil }
    // Aufrecht zeichnen, damit Foto und Rahmen zusammenpassen
    let scale = min(1, 2600 / max(photo.size.width, photo.size.height))
    let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      photo.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let image = upright.cgImage, let jpeg = upright.jpegData(compressionQuality: 0.8) else { return nil }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Deutsch kann Vision erst ab iOS 16; nicht unterstützte Sprachen ließen die Erkennung scheitern
    let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    request.recognitionLanguages = ["de-DE", "en-US"].filter(supported.contains)
    request.usesLanguageCorrection = true
    do {
      try VNImageRequestHandler(cgImage: image).perform([request])
    } catch {
      return nil
    }
    // Vision zählt von unten links, die App von oben links
    let lines: [[Any]] = (request.results ?? []).compactMap { found in
      guard let best = found.topCandidates(1).first else { return nil }
      let b = found.boundingBox
      return [
        best.string, Double(b.minX), Double(1 - b.maxY), Double(b.maxX), Double(1 - b.minY),
        Double(best.confidence) * 100,
      ]
    }
    return [
      "lines": lines,
      "image": FlutterStandardTypedData(bytes: jpeg),
      "aspect": Double(size.width / size.height),
    ]
  }
}
