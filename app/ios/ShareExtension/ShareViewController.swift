import UIKit
import UniformTypeIdentifiers

/// Teilen-Menü: merkt sich den geteilten Link in der gemeinsamen App Group.
/// Beim nächsten Öffnen holt die App ihn ab und startet den Import.
/// (Eine Erweiterung darf die eigene App nicht selbst öffnen.)
class ShareViewController: UIViewController {
  static let group = "group.de.retropeter.codexculinarium"
  private var handled = false

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !handled else { return }
    handled = true
    Task { await handle() }
  }

  private var german: Bool {
    Locale.preferredLanguages.first?.hasPrefix("de") ?? false
  }

  @MainActor
  private func handle() async {
    let text = await sharedText()
    if let text {
      UserDefaults(suiteName: Self.group)?.set(text, forKey: "sharedText")
    }
    let alert = UIAlertController(
      title: text == nil
        ? (german ? "Kein Link gefunden" : "No link found")
        : (german ? "Rezept gemerkt" : "Recipe saved"),
      message: text == nil
        ? nil
        : (german ? "Öffne Codex Culinarium, dort startet der Import." : "Open Codex Culinarium to start the import."),
      preferredStyle: .alert
    )
    alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
      self?.extensionContext?.completeRequest(returningItems: nil)
    })
    present(alert, animated: true)
  }

  /// Erster Link (oder Text mit Link) aus den geteilten Inhalten
  private func sharedText() async -> String? {
    let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    for provider in items.flatMap({ $0.attachments ?? [] }) {
      if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
         let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
        return url.absoluteString
      }
      if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
         let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
        return text
      }
    }
    return nil
  }
}
