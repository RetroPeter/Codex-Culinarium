import 'dart:math';
import 'dart:ui' show Rect;

import 'recipe_parser.dart' show isBareAmount;

/// Eine erkannte Textzeile. [box] liegt zwischen 0 und 1, bezogen auf das Foto; [confidence] 0–100.
class OcrLine {
  const OcrLine(this.text, this.box, this.confidence);

  final String text;
  final Rect box;
  final double confidence;
}

/// Fügt Mengen und Zutaten zusammen, die in zwei Spalten nebeneinander stehen („250 g“ | „Mehl“),
/// und bringt die Zeilen mit [reorder] in Lesereihenfolge (Spalte für Spalte).
List<OcrLine> arrangeLines(List<OcrLine> input, {bool reorder = false}) {
  final lines = [...input];
  for (final a in input) {
    if (!isBareAmount(a.text)) continue;
    OcrLine? best;
    for (final b in lines) {
      if (identical(a, b) || b.box.left < a.box.right - 0.01 || b.box.left - a.box.right > 0.2) continue;
      if (isBareAmount(b.text)) continue;
      final overlap = min(a.box.bottom, b.box.bottom) - max(a.box.top, b.box.top);
      if (overlap < min(a.box.height, b.box.height) * 0.5) continue;
      if (best == null || b.box.left < best.box.left) best = b;
    }
    if (best == null || !lines.contains(a)) continue;
    lines[lines.indexOf(a)] = OcrLine(
      '${a.text.trim()} ${best.text.trim()}',
      a.box.expandToInclude(best.box),
      min(a.confidence, best.confidence),
    );
    lines.remove(best);
  }
  return reorder ? _readingOrder(lines) : lines;
}

/// Lücke zwischen zwei Spalten; null, wenn es nur eine Spalte gibt
double? _columnGap(List<OcrLine> l) {
  final byLeft = [...l]..sort((a, b) => a.box.left.compareTo(b.box.left));
  var right = byLeft.first.box.right;
  for (var i = 1; i < byLeft.length; i++) {
    final left = byLeft[i].box.left;
    if (left - right > 0.025 && i >= 2 && byLeft.length - i >= 2) return (left + right) / 2;
    right = max(right, byLeft[i].box.right);
  }
  return null;
}

List<OcrLine> _readingOrder(List<OcrLine> l) {
  final byTop = [...l]..sort((a, b) => a.box.top.compareTo(b.box.top));
  if (l.length < 4) return byTop;
  // Überschriften über die ganze Breite: oben abtrennen, bis darunter Spalten erkennbar sind
  for (var k = 0; k <= byTop.length - 4; k++) {
    final below = byTop.sublist(k);
    final x = _columnGap(below);
    if (x == null) continue;
    return [
      ...byTop.take(k),
      ..._readingOrder(below.where((e) => e.box.center.dx < x).toList()),
      ..._readingOrder(below.where((e) => e.box.center.dx >= x).toList()),
    ];
  }
  return byTop;
}

/// Typische Lesefehler in Zutatenzeilen: das kleine „l“ (Liter) wird zur 1, „ml“ zu „mi“, Brüche zu „%“.
/// Der zweite Wert sagt, ob die Stelle geprüft werden sollte.
(String, bool) fixOcrText(String raw) {
  var s = raw.trim();
  final before = s;
  // „1 1 Gemüsebrühe“, „1 | Gemüsebrühe“
  s = s.replaceFirstMapped(RegExp(r'^(\d{1,2}(?:[.,]\d+)?|[½¼¾]) ?[|1I](?= \p{Lu})', unicode: true), (m) {
    // „11 Gemüsebrühe“: nur bei Flüssigem ist die zweite 1 ein Liter
    final glued = !m[0]!.contains(' ');
    final liquid = RegExp(
      r'(brühe|milch|wasser|sahne|fond|wein|saft|öl|bier|stock|water|milk|broth)\b',
      caseSensitive: false,
    ).hasMatch(s);
    return glued && !liquid ? m[0]! : '${m[1]} l';
  });
  s = s.replaceFirstMapped(RegExp(r'^(\d+) ?m[iI1|]\b'), (m) => '${m[1]} ml');
  // Unlesbarer Bruch: nicht raten, die Menge bleibt sichtbar offen
  s = s.replaceFirst(
    RegExp(r'^(?:%|¥|“|"|\*|\?|Y%|Ya|Ys)\s*(?=(?:TL|EL|kg|l|Bund|Tasse|Stange|Pck|tsp|tbsp|cup)\b)'),
    '? ',
  );
  return (s, s != before);
}
