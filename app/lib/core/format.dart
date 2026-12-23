import '../l10n/app_localizations.dart';
import 'models.dart';

/// Einheiten, bei denen Brüche besser lesbar sind als Kommazahlen („½ TL“ statt „0,5 TL“)
const _fractionUnits = {
  '',
  'EL',
  'TL',
  'Msp.',
  'Prise',
  'Prisen',
  'Stück',
  'Bund',
  'Dose',
  'Dosen',
  'Becher',
  'Packung',
  'Päckchen',
  'Tasse',
  'Tassen',
  'Zehe',
  'Zehen',
  'Würfel',
  'cup',
  'cups',
  'tbsp',
  'tsp',
};

final _fractions = <(double, String)>[(0.25, '¼'), (0.5, '½'), (0.75, '¾'), (1 / 3, '⅓'), (2 / 3, '⅔')];

/// Zahl für die Anzeige: höchstens zwei Nachkommastellen, deutsches Komma.
String formatNumber(double v, {String decimal = ','}) {
  if ((v - v.round()).abs() < 0.005) return v.round().toString();
  final rounded = v >= 100
      ? v.round().toString()
      : v >= 10
      ? v.toStringAsFixed(1)
      : v.toStringAsFixed(2);
  final trimmed = rounded.contains('.')
      ? rounded.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : rounded;
  return trimmed.replaceAll('.', decimal);
}

/// Menge passend zur Einheit; Gramm wird oberhalb von 1000 nicht umgerechnet.
String formatAmount(double v, String unit, {String decimal = ','}) {
  if (_fractionUnits.contains(unit) && v < 20) {
    final whole = v.floor();
    final rest = v - whole;
    if (rest < 0.03) return '$whole';
    for (final (value, sign) in _fractions) {
      if ((rest - value).abs() < 0.04) {
        return whole == 0 ? sign : '$whole$sign';
      }
    }
  }
  return formatNumber(v, decimal: decimal);
}

/// „250 g“, „1–2“, „½ TL“ oder leer, mit Umrechnung auf andere Portionen
String amountText(Ingredient i, double factor, {String decimal = ','}) {
  final a = i.amount;
  if (a == null) return i.unit;
  final from = formatAmount(a * factor, i.unit, decimal: decimal);
  final max = i.amountMax;
  final value = max == null ? from : '$from–${formatAmount(max * factor, i.unit, decimal: decimal)}';
  return i.unit.isEmpty ? value : '$value ${i.unit}';
}

/// Zutat mit Hinweis: „Ingwer, frisch“
String foodText(Ingredient i) => i.note.isEmpty ? i.food : '${i.food}, ${i.note}';

/// Minuten lesbar: „35 Min.“, „1 Std. 20 Min.“
String formatMinutes(int minutes, {String min = 'Min.', String hour = 'Std.'}) {
  if (minutes < 60) return '$minutes $min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h $hour' : '$h $hour $m $min';
}

/// Timer-Anzeige „14:32“ bzw. „1:05:00“
String formatClock(Duration d) {
  final neg = d.isNegative;
  final s = d.inSeconds.abs();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  final text = h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  return neg ? '-$text' : text;
}

/// Tag als „JJJJ-MM-TT“
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) {
  final p = key.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// [n] Kalendertage weiter. Nicht über `Duration`: Am Tag der Zeitumstellung sind es 23 oder 25 Stunden.
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Montag der Woche, in der [d] liegt
DateTime weekStart(DateTime d) => addDays(d, DateTime.monday - d.weekday);

/// Kalenderwoche nach ISO 8601
int isoWeek(DateTime d) {
  final thursday = DateTime.utc(d.year, d.month, d.day + DateTime.thursday - d.weekday);
  return 1 + thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7;
}

/// Findet Zutaten, die ein Schritt erwähnt („Die Linsen waschen“ → Linsen).
/// Geprüft wird jedes Wort der Zutat ab vier Buchstaben, ohne Groß-/Kleinschreibung.
List<(int, int, Ingredient)> mentions(String step, List<Ingredient> ingredients) {
  final lower = step.toLowerCase();
  final found = <(int, int, Ingredient)>[];
  for (final ing in ingredients) {
    final words = ing.food.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).where((w) => w.length >= 4).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final w in words) {
      // Wortstamm: Pluralendungen weglassen („Zwiebeln“ findet „Zwiebel“)
      final stem = w.length > 5 ? w.replaceAll(RegExp(r'(n|en|e|s)$'), '') : w;
      final at = lower.indexOf(stem);
      if (at < 0) continue;
      var end = at + stem.length;
      while (end < lower.length && RegExp(r'\p{L}', unicode: true).hasMatch(lower[end])) {
        end++;
      }
      var start = at;
      while (start > 0 && RegExp(r'\p{L}', unicode: true).hasMatch(lower[start - 1])) {
        start--;
      }
      if (!found.any((f) => f.$1 < end && start < f.$2)) {
        found.add((start, end, ing));
      }
      break;
    }
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found;
}

/// Menge aus der Eingabe: „2“, „1,5“, „½“, „1 1/2“, „1-2“ → (von, bis); leer → (null, null).
/// Unlesbares liefert null.
(double?, double?)? parseAmount(String input) {
  final s = input.trim();
  if (s.isEmpty) return (null, null);
  double? one(String t) {
    t = t.trim();
    if (t.isEmpty) return null;
    const vulgar = {'½': 0.5, '⅓': 1 / 3, '⅔': 2 / 3, '¼': 0.25, '¾': 0.75, '⅛': 0.125};
    final last = t.substring(t.length - 1);
    if (vulgar.containsKey(last)) {
      final head = t.substring(0, t.length - 1).trim();
      if (head.isEmpty) return vulgar[last];
      final w = double.tryParse(head.replaceAll(',', '.'));
      return w == null ? null : w + vulgar[last]!;
    }
    final parts = t.split(RegExp(r'\s+'));
    if (parts.length == 2) {
      final a = one(parts[0]);
      final b = one(parts[1]);
      return a == null || b == null ? null : a + b;
    }
    if (t.contains('/')) {
      final f = t.split('/');
      final a = double.tryParse(f[0].replaceAll(',', '.'));
      final b = double.tryParse(f[1].replaceAll(',', '.'));
      return a == null || b == null || b == 0 ? null : a / b;
    }
    return double.tryParse(t.replaceAll(',', '.'));
  }

  final range = s.split(RegExp(r'\s*[-–]\s*'));
  if (range.length == 2) {
    final a = one(range[0]);
    final b = one(range[1]);
    return a == null || b == null ? null : (a, b);
  }
  final v = one(s);
  return v == null ? null : (v, null);
}

/// Menge für ein Eingabefeld zurückverwandeln
String amountInput(Ingredient i, String decimal) {
  if (i.amount == null) return '';
  final a = formatAmount(i.amount!, i.unit, decimal: decimal);
  return i.amountMax == null ? a : '$a-${formatAmount(i.amountMax!, i.unit, decimal: decimal)}';
}

/// „415 kcal · 18 g Eiweiß · 19 g Fett“; „–“ ohne Angaben
String nutritionText(Nutrition? n, L l) {
  if (n == null) return '–';
  String num(double v) => formatNumber(v, decimal: l.decimal);
  return [
    if (n.kcal != null) '${num(n.kcal!)} kcal',
    if (n.protein != null) '${num(n.protein!)} g ${l.protein}',
    if (n.fat != null) '${num(n.fat!)} g ${l.fat}',
    if (n.carbs != null) '${num(n.carbs!)} g ${l.carbs}',
  ].join(' · ');
}
