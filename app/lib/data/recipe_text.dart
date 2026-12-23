import '../core/models.dart';
import 'ocr_layout.dart';
import 'recipe_parser.dart';

// Trennt ein Rezept, das als bloßer Text vorliegt (WhatsApp, E-Mail, PDF, abfotografierte Seite),
// in Titel, Zutaten und Schritte. Das Ergebnis prüft der Nutzer, bevor daraus ein Rezept wird.

enum LineKind { title, servings, time, nutrition, group, ingredient, step, note, skip }

/// Eine Zeile (oder ein zusammengesetzter Absatz) mit ihrer vermuteten Bedeutung
class TextLine {
  TextLine(this.text, this.kind, {this.source = const [], this.unsure = false});

  String text;
  LineKind kind;

  /// Vom Foto unsicher gelesen: im Prüffenster hervorheben
  bool unsure;

  /// Nummern der Eingabezeilen, aus denen sie entstand (für die Rahmen auf dem Foto)
  final List<int> source;

  @override
  String toString() => '${kind.name}: $text';
}

enum _Part { unknown, ingredients, steps, nutrition }

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);

final _ingredientsHead = _re(r'^(die\s+)?(zutaten|zutatenliste|einkaufsliste|ingredients?)\b');
final _stepsHead = _re(
  r"^(die\s+)?(zubereitung|anleitung|arbeitsschritte|so geht('?s| es)|und so geht('?s| es)|so wird('?s| es) gemacht|"
  r'instructions?|directions?|method|preparation|steps)(?!\p{L})',
);
final _nutritionHead = _re(r'^(nährwerte|nährwertangaben|nutrition)\b');
final _yield = _re(
  r'(?:für|fuer|ergibt|reicht für|serves|for|makes|yields)?\s*(?:ca\.?\s*)?(\d{1,3})(?:\s*[-–]\s*\d{1,3})?\s*'
  r'(portion(?:en)?|pers(?:onen|\.)?|stück|stk\.?|servings?|people|persons?)(?!\p{L})',
);
final _serves = _re(r'^(?:serves|portionen|servings|personen)\s*:?\s*(\d{1,3})$');
final _timeWord = _re(
  r'(vorbereitung|arbeitszeit|zubereitungszeit|kochzeit|backzeit|garzeit|gesamtzeit|kochen|backen|'
  r'prep(?:aration)?(?: time)?|cook(?:ing)?(?: time)?|bake time|total(?: time)?)\s*:?\s*(?:ca\.?\s*)?'
  r'((?:\d+(?:[.,]\d+)?\s*(?:std|stunden?|h|hours?|hrs?|min|minuten|minutes?)(?!\p{L})\.?\s*(?:und\s+)?)+)',
);
final _duration = _re(r'(\d+(?:[.,]\d+)?)\s*(std|stunden?|h|hours?|hrs?|min|minuten|minutes?)(?!\p{L})');
final _farewell = _re(
  r'^(guten appetit|lasst es euch|lass es dir|viel spaß|viel spass|bon app[ée]tit|enjoy|liebe grüße|lg\b|vg\b|'
  r'gruß|grüße|hallo\b|hi\b|quelle:|source:|https?://|www\.|#\p{L}|seite \d+$|\d{1,3}$)',
);
final _note = _re(r'^(notiz(?:en)?|tipps?|hinweise?|notes?|tips?)\s*:\s*');
final _numbered = _re(r'^(?:schritt|step)?\s*\d{1,2}\s*[.):]\s+(?=[\p{L}\d])');

/// Absender und Uhrzeit aus kopierten Chats: „[12.03.24, 18:22] Oma: …“
final _chat = _re(r'^\[?\d{1,2}[./]\d{1,2}[./]\d{2,4},?\s+\d{1,2}:\d{2}(?::\d{2})?\]?\s*(?:-\s*)?(?:[^:]{1,40}:\s*)?');
final _bullet = _re(r'^(?:[-–—•*·▪●○◦‣□☐✓✔➤►]+|\p{Extended_Pictographic}\uFE0F?)\s*(?=\S)');

/// Sieht der Text nach einem ganzen Rezept aus und nicht nur nach einem Link mit Grußzeile?
bool looksLikeRecipe(String text) {
  final lines = splitRecipeText(text);
  return lines.where((l) => l.kind == LineKind.ingredient).length >= 2 && lines.length >= 4;
}

String _tidy(String raw) {
  var s = clean(raw).replaceFirst(_chat, '');
  // Hervorhebungen aus Messengern und Markdown
  s = s.replaceAllMapped(RegExp(r'(\*{1,2}|_{1,2})(\S(?:.*?\S)?)\1(?=\W|$)'), (m) => m[2]!);
  return s.replaceFirst(RegExp(r'^#+\s+'), '').replaceFirst(_bullet, '').trim();
}

bool _hasAmount(String s) {
  final i = parseIngredient(s);
  return i.amount != null && i.food.isNotEmpty;
}

int _words(String s) => s.split(' ').length;

bool _endsSentence(String s) => RegExp(r'[.!?:;)]$').hasMatch(s);

/// Teilt [text] in Zeilen auf und ordnet jede zu.
List<TextLine> splitRecipeText(String text) => classifyLines(text.split('\n'));

/// Zeilen aus der Texterkennung: Unsicheres wird markiert
List<TextLine> classifyOcr(List<OcrLine> input) {
  final fixed = [for (final l in input) fixOcrText(l.text)];
  final out = classifyLines([for (final f in fixed) f.$1]);
  for (final l in out) {
    l.unsure = l.kind != LineKind.skip && l.source.any((n) => fixed[n].$2 || input[n].confidence < _reliable);
  }
  return out;
}

/// Darunter gilt eine Zeile als unsicher gelesen (Erfahrungswert aus Testfotos, 0–100)
const _reliable = 78;

/// Wie [splitRecipeText], für einzelne Zeilen. Leere Zeilen trennen Absätze.
List<TextLine> classifyLines(List<String> input) {
  final out = <TextLine>[];
  var part = _Part.unknown;
  var hasTitle = false;
  var gap = true;
  var numbering = false;

  void add(String s, LineKind k, List<int> src) => out.add(TextLine(s, k, source: src));

  for (var n = 0; n < input.length; n++) {
    var line = _tidy(input[n]);
    if (line.isEmpty) {
      gap = true;
      continue;
    }
    final src = [n];
    final afterGap = gap;
    gap = false;

    // Überschriften legen fest, was danach kommt
    final head = switch (line) {
      _ when _words(line) <= 7 && _ingredientsHead.hasMatch(line) => _Part.ingredients,
      _ when _words(line) <= 5 && _stepsHead.hasMatch(line) && !_timeWord.hasMatch(line) => _Part.steps,
      _ when _words(line) <= 5 && _nutritionHead.hasMatch(line) && !line.contains(RegExp(r'\d')) => _Part.nutrition,
      _ => null,
    };
    if (head != null) {
      part = head;
      final y = _yield.firstMatch(line);
      if (y != null) add(y[0]!.trim(), LineKind.servings, src);
      continue;
    }

    if (_farewell.hasMatch(line) && !(part != _Part.steps && _hasAmount(line))) {
      add(line, LineKind.skip, src);
      continue;
    }

    if (_note.hasMatch(line) && line.length > 12) {
      add(line, LineKind.note, src);
      continue;
    }

    // Nährwerte, Zeiten und Portionen stehen meist in kurzen eigenen Zeilen
    if ((part == _Part.nutrition || line.length <= 120) && nutritionFromText(line) != null) {
      add(line, LineKind.nutrition, src);
      continue;
    }
    final times = _timeWord.allMatches(line).fold(0, (a, m) => a + m[0]!.length);
    final y = _yield.firstMatch(line) ?? _serves.firstMatch(line);
    final short = line.length <= 90 && part != _Part.steps;
    if (short && times > 0 && times + (y?[0]!.length ?? 0) >= line.length * 0.6) {
      add(line, LineKind.time, src);
      if (y != null) add(y[0]!.trim(), LineKind.servings, src);
      continue;
    }
    if (short && y != null && y[0]!.trim().length >= line.length * 0.6) {
      add(y[0]!.trim(), LineKind.servings, src);
      continue;
    }

    if (!hasTitle && part == _Part.unknown && !_hasAmount(line) && line.length <= 90) {
      hasTitle = true;
      // „Omas Kartoffelsuppe (4 Portionen)“
      if (y != null) {
        final title = line.replaceFirst(y[0]!, '').replaceAll(RegExp(r'[(\[,–:·-]*\s*[)\]]*\s*$'), '').trim();
        if (title.isNotEmpty) {
          add(title, LineKind.title, src);
          add(y[0]!.trim(), LineKind.servings, src);
          continue;
        }
      }
      add(line, LineKind.title, src);
      continue;
    }

    final numbered = _numbered.hasMatch(line);
    final last = out.lastOrNull;

    if (part != _Part.steps && !numbered) {
      // Menge und Zutat in zwei Spalten: „250 g“, dann „Mehl“
      if (last != null && last.kind == LineKind.ingredient && isBareAmount(last.text) && !_hasAmount(line)) {
        last.text = '${last.text} $line';
        last.source.addAll(src);
        continue;
      }
      if (isBareAmount(line) || (_hasAmount(line) && _words(line) <= 12 && !_isSentence(line))) {
        add(line, LineKind.ingredient, src);
        if (part == _Part.unknown) part = _Part.ingredients;
        continue;
      }
      if (part == _Part.ingredients) {
        // „Für den Teig:“
        if (line.endsWith(':') && _words(line) <= 6 ||
            _re(r'^für (den|die|das)\b').hasMatch(line) && _words(line) <= 5) {
          add(line.replaceFirst(RegExp(r':$'), ''), LineKind.group, src);
          continue;
        }
        // Umbruch mitten in der Zutat: „(ca. 200 g,“ / „geputzt)“
        final open = last != null && '('.allMatches(last.text).length > ')'.allMatches(last.text).length;
        if (last != null && last.kind == LineKind.ingredient && !afterGap && (open || line.startsWith('('))) {
          last.text = '${last.text} $line';
          last.source.addAll(src);
          continue;
        }
        // Zutaten ohne Menge: „Salz und Pfeffer“
        if (_words(line) <= 6 && !line.endsWith('.') && !(afterGap && _words(line) > 4)) {
          add(line, LineKind.ingredient, src);
          continue;
        }
      }
    }

    part = _Part.steps;
    numbering = numbering || numbered;
    // Fortsetzung eines umbrochenen Satzes; bei nummerierten Schritten gehört alles bis zur nächsten Nummer dazu
    if (last != null &&
        last.kind == LineKind.step &&
        !afterGap &&
        !numbered &&
        (numbering || !_endsSentence(last.text))) {
      last.text = _join(last.text, line);
      last.source.addAll(src);
      continue;
    }
    add(line.replaceFirst(_numbered, ''), LineKind.step, src);
  }
  _splitOnlyStep(out);
  return out;
}

/// „2 Minuten kochen und umrühren.“ ist keine Zutat.
bool _isSentence(String s) =>
    (RegExp(r'[.!]$').hasMatch(s) && _words(s) > 4) ||
    _re(r'^\d+(?:[.,]\d+)?(?:\s*[-–]\s*\d+)?\s*(min|minuten|minutes|std|stunden?|hours?|°|grad)\b').hasMatch(s);

String _join(String a, String b) {
  // Silbentrennung am Zeilenende: „schnei-“ + „den“
  if (RegExp(r'\p{Ll}-$', unicode: true).hasMatch(a) && RegExp(r'^\p{Ll}', unicode: true).hasMatch(b)) {
    return a.substring(0, a.length - 1) + b;
  }
  return '$a $b';
}

/// Steht die ganze Zubereitung in einem langen Absatz, wird sie satzweise geteilt: Der Kochmodus
/// zeigt sonst alles auf einmal. Kurze Sätze bleiben beieinander.
void _splitOnlyStep(List<TextLine> lines) {
  final steps = lines.where((l) => l.kind == LineKind.step).toList();
  if (steps.length != 1 || steps.first.text.length < 200) return;
  final only = steps.first;
  const abbreviations = {
    'ca',
    'min',
    'std',
    'evtl',
    'bzw',
    'usw',
    'z.b',
    'z. b',
    'el',
    'tl',
    'inkl',
    'd.h',
    'nr',
    'max',
  };
  final parts = <String>[];
  var start = 0;
  for (final m in RegExp(r'[.!]\s+(?=\p{Lu})', unicode: true).allMatches(only.text)) {
    final word = only.text.substring(start, m.start).split(' ').last.toLowerCase();
    if (abbreviations.contains(word) || m.start - start < 40) continue;
    parts.add(only.text.substring(start, m.start + 1).trim());
    start = m.end;
  }
  parts.add(only.text.substring(start).trim());
  if (parts.length < 2) return;
  final at = lines.indexOf(only);
  lines.replaceRange(at, at + 1, [for (final p in parts) TextLine(p, LineKind.step, source: only.source)]);
}

/// Nährwerte aus einer Zeile wie „Pro Portion ca. 415 kcal, 18 g E, 19 g F, 39 g KH“;
/// null, wenn keine Kalorien und nicht wenigstens zwei andere Angaben darin stehen.
Nutrition? nutritionFromText(String s) {
  double? gram(String names) {
    final after = _re('(?:$names)\\s*:?\\s*(\\d+(?:[.,]\\d+)?)\\s*g(?!\\p{L})').firstMatch(s);
    final before = _re('(\\d+(?:[.,]\\d+)?)\\s*g\\s*(?:$names)(?!\\p{L})').firstMatch(s);
    final m = before ?? after;
    return m == null ? null : firstNumber(m[1]!);
  }

  final n = Nutrition(
    kcal: _re('kcal|kalorien|calories').hasMatch(s) && s.contains(RegExp(r'\d')) ? parseKcal(s) : null,
    protein: gram(r'eiweiß|eiweiss|protein|ew|e'),
    fat: gram(r'fett|fat|f'),
    carbs: gram(r'kohlenhydrate?|carbohydrates?|carbs?|kh'),
  );
  final others = [n.protein, n.fat, n.carbs].nonNulls.length;
  // „20 g Fett“ kann auch eine Zutat sein
  return n.kcal != null || others >= 2 || (others == 1 && _re(r'^(eiweiß|protein|kohlenhydrate|carb)').hasMatch(s))
      ? n
      : null;
}

int _minutes(String s) => _duration.allMatches(s).fold(0, (sum, m) {
  final v = double.parse(m[1]!.replaceAll(',', '.'));
  return sum + (m[2]!.toLowerCase().startsWith('m') ? v : v * 60).round();
});

/// Rezept-Entwurf aus den geprüften Zeilen
RecipeDraft draftFromLines(List<TextLine> lines) {
  final d = RecipeDraft();
  final titles = <String>[];
  var section = '';
  double? kcal, protein, fat, carbs;
  for (final l in lines) {
    switch (l.kind) {
      case LineKind.title:
        titles.add(l.text);
      case LineKind.servings:
        final m = _yield.firstMatch(l.text);
        final v = double.tryParse(m?[1] ?? RegExp(r'\d+').firstMatch(l.text)?[0] ?? '');
        if (v != null && v > 0) d.servings = v;
        if (_re(r'stück|stk').hasMatch(l.text)) d.servingsUnit = 'Stück';
      case LineKind.time:
        final found = _timeWord.allMatches(l.text).toList();
        if (found.isEmpty && _minutes(l.text) > 0) d.cookMinutes = _minutes(l.text);
        for (final m in found) {
          final minutes = _minutes(m[2]!);
          if (minutes == 0) continue;
          if (_re(r'^(vorb|arbeit|prep)').hasMatch(m[1]!)) {
            d.prepMinutes = minutes;
          } else if (_re(r'^(gesamt|zubereitung|total)').hasMatch(m[1]!)) {
            final rest = minutes - (d.prepMinutes ?? 0);
            if (rest > 0) d.cookMinutes ??= rest;
          } else {
            d.cookMinutes = minutes;
          }
        }
      case LineKind.nutrition:
        final n = nutritionFromText(l.text);
        kcal ??= n?.kcal;
        protein ??= n?.protein;
        fat ??= n?.fat;
        carbs ??= n?.carbs;
      case LineKind.group:
        section = l.text;
      case LineKind.ingredient:
        d.ingredients.add(parseIngredient(l.text, section: section));
      case LineKind.step:
        d.steps.add(Step(l.text, stepTimer(l.text)));
      case LineKind.note:
        d.notes = [d.notes, l.text.replaceFirst(_note, '')].where((s) => s.isNotEmpty).join('\n');
      case LineKind.skip:
        // „Quelle: https://…“
        d.sourceUrl ??= RegExp(r'https?://[^\s<>"]+').firstMatch(l.text)?[0];
    }
  }
  d.name = titles.join(' ');
  d.nutrition = Nutrition(kcal: kcal, protein: protein, fat: fat, carbs: carbs).orNull;
  return d;
}
