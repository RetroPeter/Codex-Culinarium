import UIKit
import UniformTypeIdentifiers

/// Teilen-Fenster: zeigt Titel und Foto des Rezepts und legt den Link (oder einen ganzen
/// Rezepttext, z. B. aus einer E-Mail) mit „Speichern“ in die Warteliste der gemeinsamen App Group. Beim nächsten Öffnen übernimmt die App
/// alle wartenden Links ohne Rückfrage. Die Warteliste hat keine Obergrenze.
/// (Eine Erweiterung darf die eigene App nicht selbst öffnen.)
class ShareViewController: UIViewController {
  static let group = "group.de.retropeter.codexculinarium"
  static let queueKey = "sharedQueue"

  private var link: String?
  private var started = false

  private let imageView = UIImageView()
  private let spinner = UIActivityIndicatorView(style: .medium)
  private let titleLabel = UILabel()
  private let hostLabel = UILabel()
  private let noteLabel = UILabel()
  private let saveButton = UIButton(type: .system)
  private let content = UIStackView()

  private var german: Bool { Locale.preferredLanguages.first?.hasPrefix("de") ?? false }
  private func t(_ de: String, _ en: String) -> String { german ? de : en }

  // Farben der App: Pergament, Marineblau, gedämpftes Grün
  private static func color(_ light: UInt32, _ dark: UInt32) -> UIColor {
    UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) }
  }
  private static func rgb(_ v: UInt32) -> UIColor {
    UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: 1)
  }
  private let paper = ShareViewController.color(0xF8F4EA, 0x0F1A28)
  private let ink = ShareViewController.color(0x16324F, 0xF1EBDD)
  private let muted = ShareViewController.color(0x4E5D70, 0xA9B6C6)
  private let photo = ShareViewController.color(0xE9DFCB, 0x22354D)
  private let button = ShareViewController.color(0x16324F, 0xF1EBDD)
  private let onButton = ShareViewController.color(0xF1EBDD, 0x16324F)
  private let ok = ShareViewController.color(0x2E7D4F, 0x7CC79A)

  // MARK: Aufbau

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = paper

    let cancel = UIButton(type: .system)
    cancel.setTitle(t("Abbrechen", "Cancel"), for: .normal)
    cancel.tintColor = ink
    cancel.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)

    let heading = UILabel()
    heading.text = "Codex Culinarium"
    heading.font = .systemFont(ofSize: 17, weight: .semibold)
    heading.textColor = ink

    let bar = UIView()
    for v in [cancel, heading] {
      v.translatesAutoresizingMaskIntoConstraints = false
      bar.addSubview(v)
    }
    NSLayoutConstraint.activate([
      cancel.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
      cancel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
      heading.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
      heading.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
      bar.heightAnchor.constraint(equalToConstant: 44),
    ])

    imageView.backgroundColor = photo
    imageView.contentMode = .scaleAspectFill
    imageView.clipsToBounds = true
    imageView.layer.cornerRadius = 14
    imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor, multiplier: 10.0 / 16.0).isActive = true
    spinner.color = muted
    spinner.translatesAutoresizingMaskIntoConstraints = false
    imageView.addSubview(spinner)
    spinner.centerXAnchor.constraint(equalTo: imageView.centerXAnchor).isActive = true
    spinner.centerYAnchor.constraint(equalTo: imageView.centerYAnchor).isActive = true

    titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
    titleLabel.textColor = ink
    titleLabel.numberOfLines = 3
    hostLabel.font = .systemFont(ofSize: 14)
    hostLabel.textColor = muted
    noteLabel.font = .systemFont(ofSize: 14)
    noteLabel.textColor = muted
    noteLabel.numberOfLines = 0

    var config = UIButton.Configuration.filled()
    config.baseBackgroundColor = button
    config.baseForegroundColor = onButton
    config.cornerStyle = .large
    config.title = t("Speichern", "Save")
    saveButton.configuration = config
    saveButton.heightAnchor.constraint(equalToConstant: 50).isActive = true
    saveButton.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)

    content.axis = .vertical
    content.spacing = 10
    for v in [imageView, titleLabel, hostLabel, noteLabel] { content.addArrangedSubview(v) }
    content.setCustomSpacing(16, after: imageView)
    content.setCustomSpacing(2, after: titleLabel)

    let page = UIStackView(arrangedSubviews: [bar, content, UIView(), saveButton])
    page.axis = .vertical
    page.spacing = 14
    page.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(page)
    let guide = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      page.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
      page.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
      page.topAnchor.constraint(equalTo: guide.topAnchor, constant: 8),
      page.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -16),
    ])

    titleLabel.text = t("Wird geladen …", "Loading …")
    saveButton.isEnabled = false
    showWaiting()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !started else { return }
    started = true
    Task { await load() }
  }

  // MARK: Ablauf

  @MainActor
  private func load() async {
    let shared = await sharedText()
    if let shared, Self.isRecipeText(shared) {
      // Ganzer Rezepttext: die App ordnet ihn beim nächsten Öffnen zu
      link = shared
      spinner.stopAnimating()
      imageView.isHidden = true
      titleLabel.text = shared.split(whereSeparator: \.isNewline).first.map(String.init)
      hostLabel.text = t("Rezepttext", "Recipe text")
      saveButton.isEnabled = true
      return
    }
    guard let shared, let found = Self.firstLink(shared) else {
      spinner.stopAnimating()
      imageView.isHidden = true
      titleLabel.text = t("Kein Link gefunden", "No link found")
      hostLabel.text = t("Teile eine Rezeptseite aus Safari oder einer anderen App.",
                         "Share a recipe page from Safari or another app.")
      saveButton.configuration?.title = t("Schließen", "Close")
      saveButton.isEnabled = true
      return
    }
    link = found
    hostLabel.text = URL(string: found)?.host ?? found
    saveButton.isEnabled = true
    spinner.startAnimating()

    let preview = await Self.preview(of: found)
    spinner.stopAnimating()
    titleLabel.text = preview.title ?? URL(string: found)?.host ?? found
    if let image = preview.image { imageView.image = image }
  }

  private func save() {
    // Ohne Link ist der Knopf „Schließen“
    guard let link, let defaults = UserDefaults(suiteName: Self.group) else { return close() }
    var queue = defaults.stringArray(forKey: Self.queueKey) ?? []
    if !queue.contains(link) { queue.append(link) }
    defaults.set(queue, forKey: Self.queueKey)
    showSaved(count: queue.count)
  }

  private func close() {
    extensionContext?.completeRequest(returningItems: nil)
  }

  /// Hinweis, wenn schon Rezepte auf die App warten
  private func showWaiting() {
    let waiting = UserDefaults(suiteName: Self.group)?.stringArray(forKey: Self.queueKey)?.count ?? 0
    noteLabel.text = waiting == 0 ? nil
      : t("Bereits in der Warteliste: \(waiting)", "Already waiting: \(waiting)")
    noteLabel.isHidden = waiting == 0
  }

  private func showSaved(count: Int) {
    saveButton.isEnabled = false
    let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    check.tintColor = ok
    check.contentMode = .scaleAspectFit
    check.heightAnchor.constraint(equalToConstant: 56).isActive = true
    let done = UILabel()
    done.text = t("Gespeichert", "Saved")
    done.font = .systemFont(ofSize: 20, weight: .semibold)
    done.textColor = ink
    done.textAlignment = .center
    let info = UILabel()
    info.text = count > 1
      ? t("\(count) Rezepte warten. Culinarium übernimmt sie beim nächsten Öffnen.",
          "\(count) recipes waiting. Culinarium imports them next time you open it.")
      : t("Culinarium übernimmt das Rezept beim nächsten Öffnen.",
          "Culinarium imports the recipe next time you open it.")
    info.font = .systemFont(ofSize: 15)
    info.textColor = muted
    info.textAlignment = .center
    info.numberOfLines = 0
    let stack = UIStackView(arrangedSubviews: [check, done, info])
    stack.axis = .vertical
    stack.spacing = 8
    UIView.transition(with: content, duration: 0.2, options: .transitionCrossDissolve) {
      self.content.arrangedSubviews.forEach { $0.isHidden = true }
      self.content.addArrangedSubview(stack)
      self.saveButton.alpha = 0
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.close() }
  }

  // MARK: Geteilte Inhalte

  /// Erster Link oder Text aus den geteilten Inhalten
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

  /// Mindestens fünf gefüllte Zeilen: ein Rezept und nicht nur ein Link mit Grußzeile
  static func isRecipeText(_ text: String) -> Bool {
    text.split(whereSeparator: \.isNewline)
      .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      .count >= 5
  }

  /// Erste Webadresse im Text („Schau dir das an: https://…“)
  static func firstLink(_ text: String) -> String? {
    guard let range = text.range(of: #"https?://[^\s<>"]+"#, options: .regularExpression) else { return nil }
    return String(text[range])
  }

  // MARK: Vorschau

  /// Titel und Foto aus den Kopfdaten der Seite (og:title, og:image). Fehlschläge sind still:
  /// gespeichert wird trotzdem, den eigentlichen Import macht die App.
  static func preview(of link: String) async -> (title: String?, image: UIImage?) {
    guard let url = URL(string: link) else { return (nil, nil) }
    var request = URLRequest(url: url, timeoutInterval: 8)
    request.setValue(agent, forHTTPHeaderField: "User-Agent")
    request.setValue("de,en;q=0.8", forHTTPHeaderField: "Accept-Language")
    guard let page = try? await URLSession.shared.data(for: request) else { return (nil, nil) }
    let head = page.0.prefix(1_500_000)
    guard let html = String(data: head, encoding: .utf8) ?? String(data: head, encoding: .isoLatin1) else {
      return (nil, nil)
    }

    let title = meta("og:title", in: html) ?? tag("title", in: html)
    var image: UIImage?
    if let src = meta("og:image", in: html),
       let imageURL = URL(string: src, relativeTo: page.1.url ?? url) {
      var imageRequest = URLRequest(url: imageURL, timeoutInterval: 8)
      imageRequest.setValue(agent, forHTTPHeaderField: "User-Agent")
      imageRequest.setValue(link, forHTTPHeaderField: "Referer")
      if let loaded = try? await URLSession.shared.data(for: imageRequest), loaded.0.count < 15_000_000 {
        image = UIImage(data: loaded.0)
      }
    }
    return (title, image)
  }

  private static let agent =
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

  /// Inhalt eines <meta property="…" content="…">, egal in welcher Reihenfolge
  private static func meta(_ name: String, in html: String) -> String? {
    for pattern in [
      #"<meta[^>]+(?:property|name)=["']\#(name)["'][^>]*content=["']([^"']+)["']"#,
      #"<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name)=["']\#(name)["']"#,
    ] {
      if let value = capture(pattern, in: html) { return value }
    }
    return nil
  }

  private static func tag(_ name: String, in html: String) -> String? {
    capture("<\(name)[^>]*>([^<]+)</\(name)>", in: html)
  }

  private static func capture(_ pattern: String, in html: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
          let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
          let range = Range(match.range(at: 1), in: html)
    else { return nil }
    let value = decode(String(html[range])).trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? nil : value
  }

  /// Die häufigsten HTML-Zeichen (Chefkoch & Co. schreiben Umlaute meist direkt)
  private static func decode(_ s: String) -> String {
    var out = s
    for (entity, char) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&#039;", "'"),
                           ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
      out = out.replacingOccurrences(of: entity, with: char)
    }
    return out
  }
}
