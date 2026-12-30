import 'dart:convert';

import '../core/models.dart';

// Liest Rezepte aus Webseiten (schema.org/JSON-LD) und zerlegt Zutatenzeilen – auf dem Gerät,
// damit der Import auch ohne Server klappt. Gleiche Regeln wie im Server (parse.rs, import.rs).

const _units = {
  'g': 'g',
  'gr': 'g',
  'gr.': 'g',
  'gramm': 'g',
  'kg': 'kg',
  'kilo': 'kg',
  'mg': 'mg',
  'ml': 'ml',
  'cl': 'cl',
  'dl': 'dl',
  'l': 'l',
  'liter': 'l',
  'el': 'EL',
  'el.': 'EL',
  'essl.': 'EL',
  'esslöffel': 'EL',
  'tl': 'TL',
  'tl.': 'TL',
  'teel.': 'TL',
  'teelöffel': 'TL',
  'msp': 'Msp.',
  'msp.': 'Msp.',
  'messerspitze': 'Msp.',
  'prise': 'Prise',
  'prisen': 'Prisen',
  'pr.': 'Prise',
  'stück': 'Stück',
  'stk': 'Stück',
  'stk.': 'Stück',
  'st.': 'Stück',
  'scheibe': 'Scheibe',
  'scheiben': 'Scheiben',
  'bund': 'Bund',
  'bd.': 'Bund',
  'dose': 'Dose',
  'dosen': 'Dosen',
  'ds.': 'Dose',
  'becher': 'Becher',
  'packung': 'Packung',
  'packungen': 'Packungen',
  'pck.': 'Packung',
  'pkg.': 'Packung',
  'pk.': 'Packung',
  'päckchen': 'Päckchen',
  'tasse': 'Tasse',
  'tassen': 'Tassen',
  'glas': 'Glas',
  'gläser': 'Gläser',
  'zehe': 'Zehe',
  'zehen': 'Zehen',
  'knolle': 'Knolle',
  'würfel': 'Würfel',
  'blatt': 'Blatt',
  'blätter': 'Blätter',
  'zweig': 'Zweig',
  'zweige': 'Zweige',
  'handvoll': 'Handvoll',
  'schuss': 'Schuss',
  'spritzer': 'Spritzer',
  'tropfen': 'Tropfen',
  'stange': 'Stange',
  'stangen': 'Stangen',
  'kopf': 'Kopf',
  'tube': 'Tube',
  'flasche': 'Flasche',
  'cup': 'cup',
  'cups': 'cups',
  'tbsp': 'tbsp',
  'tbsp.': 'tbsp',
  'tablespoon': 'tbsp',
  'tablespoons': 'tbsp',
  'tsp': 'tsp',
  'tsp.': 'tsp',
  'teaspoon': 'tsp',
  'teaspoons': 'tsp',
  'oz': 'oz',
  'ounce': 'oz',
  'ounces': 'oz',
  'lb': 'lb',
  'lbs': 'lb',
  'pound': 'lb',
  'pounds': 'lb',
  'pinch': 'pinch',
  'clove': 'clove',
  'cloves': 'cloves',
  'can': 'can',
  'cans': 'cans',
  'slice': 'slice',
  'slices': 'slices',
  'bunch': 'bunch',
};

/// Einheit zu einem Wort; versteht Chefkoch-Schreibweisen wie „Dose/n“, „Prise(n)“, „Zehe/n“.
String? _unitOf(String word) {
  final w = word.toLowerCase();
  return _units[w] ?? _units[w.replaceFirst(RegExp(r'(/(n|s|e|en)|\((n|s|e|en)\))$'), '')];
}

/// Nur eine Menge ohne Zutat: „250 g“, „3“, „ca. 1/2 TL“; „2 Möhren“ nicht.
bool isBareAmount(String s) {
  final m = RegExp(r'^(?:ca\.?\s*)?[\d½⅓⅔¼¾⅛%][\d.,/½⅓⅔¼¾⅛\s–-]*(\p{L}*\.?)$', unicode: true).firstMatch(s.trim());
  return m != null && (m[1]!.isEmpty || _unitOf(m[1]!) != null);
}

const _vulgar = {'½': 0.5, '⅓': 1 / 3, '⅔': 2 / 3, '¼': 0.25, '¾': 0.75, '⅕': 0.2, '⅛': 0.125};

double? _number(String tok) {
  final t = tok.trim();
  if (t.isEmpty) return null;
  final last = t.substring(t.length - 1);
  if (_vulgar.containsKey(last)) {
    final head = t.substring(0, t.length - 1);
    if (head.isEmpty) return _vulgar[last];
    final w = double.tryParse(head);
    return w == null ? null : w + _vulgar[last]!;
  }
  if (t.contains('/')) {
    final p = t.split('/');
    if (p.length != 2) return null;
    final a = double.tryParse(p[0]);
    final b = double.tryParse(p[1]);
    return a == null || b == null || b == 0 ? null : a / b;
  }
  final v = double.tryParse(t.replaceAll(',', '.'));
  return v != null && v.isFinite ? v : null;
}

/// Entfernt HTML-Reste, Steuerzeichen und doppelte Leerzeichen.
String clean(String s) {
  final decoded = decodeEntities(s).replaceAll(RegExp(r'<[^>]*>'), ' ');
  return decoded.replaceAll(RegExp(r'[\u0000-\u001f\u00a0]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Zerlegt eine Zutatenzeile. Klammern und Text nach einem Komma werden zum Hinweis.
Ingredient parseIngredient(String raw, {String section = ''}) {
  var line = clean(raw).replaceFirst(RegExp(r'^[-•*·–]+\s*'), '');
  double? amount;
  double? max;
  var rest = line;
  final words = line.split(' ');
  if (words.isNotEmpty) {
    final first = words.first;
    // „250g“
    final glued = RegExp(r'^([\d.,/½⅓⅔¼¾⅕⅛]+)([^\d\s].*)$').firstMatch(first);
    final range = RegExp(r'^(.+?)[-–](.+)$').firstMatch(first);
    if (glued != null && _number(glued[1]!) != null && _unitOf(glued[2]!) != null) {
      amount = _number(glued[1]!);
      rest = '${glued[2]} ${words.skip(1).join(' ')}'.trim();
    } else if (range != null && _number(range[1]!) != null && _number(range[2]!) != null) {
      amount = _number(range[1]!);
      max = _number(range[2]!);
      rest = words.skip(1).join(' ');
    } else if (_number(first) != null) {
      amount = _number(first);
      var used = 1;
      if (words.length > 1 && words[1].contains('/')) {
        final f = _number(words[1]);
        if (f != null && f < 1) {
          amount = amount! + f;
          used = 2;
        }
      }
      if (words.length > used + 1 && const {'-', '–', 'bis', 'to'}.contains(words[used])) {
        final v = _number(words[used + 1]);
        if (v != null) {
          max = v;
          used += 2;
        }
      }
      rest = words.skip(used).join(' ');
    }
  }
  var unit = '';
  if (amount != null) {
    final parts = rest.split(' ');
    final u = _unitOf(parts.first);
    if (u != null && parts.length > 1) {
      unit = u;
      rest = parts.skip(1).join(' ');
    }
  }
  // Pluralzeichen direkt am Wort: „Tomate(n)“ → „Tomate“
  rest = rest.replaceAllMapped(RegExp(r'(\p{L})\((n|s|e|en|er)\)', unicode: true), (m) => m[1]!);
  final notes = <String>[];
  rest = rest.replaceAllMapped(RegExp(r'\(([^)]*)\)'), (m) {
    notes.add(m[1]!.trim());
    return ' ';
  });
  rest = rest.replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp(r'^,\s*'), '').trim();
  var food = rest;
  final comma = rest.indexOf(',');
  if (comma >= 0) {
    food = rest.substring(0, comma).trim();
    notes.add(rest.substring(comma + 1).trim());
  }
  if (food.isEmpty) food = line;
  return Ingredient(
    section: section,
    amount: amount,
    amountMax: amount == null ? null : max,
    unit: unit,
    food: food,
    note: notes.where((n) => n.isNotEmpty).join(', '),
  );
}

/// Mehrere Zeilen; Zeilen, die mit „:“ enden, werden zur Gruppe.
List<Ingredient> parseIngredientLines(String text) {
  var section = '';
  final out = <Ingredient>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.endsWith(':') && _number(line.split(' ').first) == null) {
      section = line.substring(0, line.length - 1).trim();
      continue;
    }
    out.add(parseIngredient(line, section: section));
  }
  return out;
}

/// ISO-Dauer wie „PT1H30M“ in Minuten
int? isoMinutes(String s) {
  final m = RegExp(
    r'^P(?:(\d+(?:[.,]\d+)?)D)?(?:T(?:(\d+(?:[.,]\d+)?)H)?(?:(\d+(?:[.,]\d+)?)M)?(?:(\d+(?:[.,]\d+)?)S)?)?$',
    caseSensitive: false,
  ).firstMatch(s.trim());
  if (m == null) return null;
  double v(int i) => double.tryParse((m[i] ?? '0').replaceAll(',', '.')) ?? 0;
  final total = (v(1) * 1440 + v(2) * 60 + v(3) + v(4) / 60).round();
  return total > 0 && total < 100000 ? total : null;
}

/// Erste Zeitangabe in einem Schritt in Sekunden („15 Minuten“, „10-12 Min.“ → größerer Wert)
int? stepTimer(String text) {
  final m = RegExp(
    r'(\d+(?:[.,]\d+)?)(?:\s*[-–]\s*(\d+(?:[.,]\d+)?))?\s*(min|minute|minuten|minutes|std|stunde|stunden|hour|hours|h|sek|sekunden|sec|seconds)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  final a = double.tryParse(m[1]!.replaceAll(',', '.')) ?? 0;
  final b = m[2] == null ? 0.0 : double.tryParse(m[2]!.replaceAll(',', '.')) ?? 0;
  final value = a > b ? a : b;
  final u = m[3]!.toLowerCase();
  final factor = u.startsWith('min') ? 60 : (u.startsWith('s') ? 1 : 3600);
  final secs = (value * factor).round();
  return secs >= 1 && secs <= 48 * 3600 ? secs : null;
}

/// Ergebnis des Imports: Entwurf, Adresse des Fotos, vollständig?
class ParsedPage {
  ParsedPage(this.draft, this.imageUrl, this.complete, [this.images = const []]);

  final RecipeDraft draft;
  final String? imageUrl;
  final bool complete;

  /// Foto-Adressen in der Reihenfolge, in der sie versucht werden (Rezeptangaben, dann Vorschaubild)
  final List<String> images;
}

/// Vergleichswert einer Rezeptadresse: ohne http/https, „www.“, Schrägstrich am Ende, Sprungmarke
/// und Werbe-Kennungen (utm_…, fbclid …). Null, wenn es keine Webadresse ist.
String? sourceKey(String? url) {
  final u = url == null ? null : Uri.tryParse(url.trim());
  if (u == null || (u.scheme != 'http' && u.scheme != 'https') || u.host.isEmpty) return null;
  const tracking = {'fbclid', 'gclid', 'igshid', 'mc_cid', 'mc_eid'};
  final query = [
    for (final p in u.query.split('&'))
      if (p.isNotEmpty && !p.toLowerCase().startsWith('utm_') && !tracking.contains(p.split('=').first.toLowerCase()))
        p,
  ].join('&');
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final port = u.hasPort && u.port != (u.scheme == 'https' ? 443 : 80) ? ':${u.port}' : '';
  final path = u.path.replaceFirst(RegExp(r'/+$'), '');
  return '$host$port$path${query.isEmpty ? '' : '?$query'}';
}

/// Rezept, das schon von derselben Adresse stammt (für die Rückfrage beim Import)
Recipe? recipeFromSource(Iterable<Recipe> recipes, String? url) {
  final key = sourceKey(url);
  if (key == null) return null;
  for (final r in recipes) {
    if (sourceKey(r.sourceUrl) == key) return r;
  }
  return null;
}

/// Sucht das Rezept in einer Seite (JSON-LD). Ohne Rezeptangaben: Titel und Vorschaubild.
ParsedPage? parsePage(String html, Uri url) {
  final site = url.host.replaceFirst(RegExp(r'^www\.'), '');
  final preview = _meta(html, 'og:image');
  List<String> images(String? first) => {
    for (final i in [first, preview])
      if (i != null && i.trim().isNotEmpty) url.resolve(clean(i)).toString(),
  }.toList();
  for (final m in RegExp(r'<script[^>]*ld\+json[^>]*>([\s\S]*?)</script>', caseSensitive: false).allMatches(html)) {
    Object? value;
    try {
      value = jsonDecode(m[1]!.trim());
    } catch (_) {
      continue;
    }
    final r = _findRecipe(value);
    if (r != null) {
      final p = _fromSchema(r);
      p.draft.sourceUrl = url.toString();
      p.draft.sourceName = _publisher(value) ?? site;
      final found = images(p.imageUrl);
      return ParsedPage(p.draft, found.firstOrNull, p.complete, found);
    }
  }
  final title =
      _meta(html, 'og:title') ?? RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false).firstMatch(html)?[1];
  if (title == null) return null;
  final found = images(null);
  return ParsedPage(
    RecipeDraft(
      name: clean(title),
      description: clean(_meta(html, 'og:description') ?? ''),
      sourceUrl: url.toString(),
      sourceName: site,
    ),
    found.firstOrNull,
    false,
    found,
  );
}

bool _isRecipe(Object? v) {
  if (v is! Map) return false;
  final t = v['@type'];
  if (t is String) return t.toLowerCase() == 'recipe';
  if (t is List) return t.any((x) => x is String && x.toLowerCase() == 'recipe');
  return false;
}

Map? _findRecipe(Object? v) {
  if (v is Map) {
    if (_isRecipe(v)) return v;
    for (final k in ['@graph', 'mainEntity', 'mainEntityOfPage', 'itemListElement', 'item']) {
      final f = _findRecipe(v[k]);
      if (f != null) return f;
    }
  } else if (v is List) {
    for (final x in v) {
      final f = _findRecipe(x);
      if (f != null) return f;
    }
  }
  return null;
}

String? _publisher(Object? v) {
  if (v is Map) {
    final p = v['publisher'];
    if (p is Map && p['name'] is String) return clean(p['name'] as String);
    for (final x in v.values) {
      final f = _publisher(x);
      if (f != null) return f;
    }
  } else if (v is List) {
    for (final x in v) {
      final f = _publisher(x);
      if (f != null) return f;
    }
  }
  return null;
}

String _text(Object? v) => switch (v) {
  String s => clean(s),
  num n => n.toString(),
  List l when l.isNotEmpty => _text(l.first),
  Map m => _text(m['name'] ?? m['text']),
  _ => '',
};

List<String> _strings(Object? v) => switch (v) {
  String s => s.split(',').map(clean).where((x) => x.isNotEmpty).toList(),
  List l => l.map(_text).where((x) => x.isNotEmpty).toList(),
  _ => const [],
};

String? _image(Object? v) => switch (v) {
  String s => s,
  List l => l.map(_image).firstWhere((x) => x != null, orElse: () => null),
  Map m => _image(m['url'] ?? m['contentUrl']),
  _ => null,
};

void _steps(Object? v, List<Step> out) {
  if (v is String) {
    final text = decodeEntities(v).replaceAll(RegExp(r'<br\s*/?>|</p>', caseSensitive: false), '\n');
    for (final line in text.split('\n').map(clean).where((l) => l.isNotEmpty)) {
      out.add(Step(line, stepTimer(line)));
    }
  } else if (v is List) {
    for (final x in v) {
      _steps(x, out);
    }
  } else if (v is Map) {
    final type = (v['@type'] ?? '').toString().toLowerCase();
    if (type == 'howtosection' || v.containsKey('itemListElement')) {
      _steps(v['itemListElement'], out);
    } else {
      final t = _text(v['text'] ?? v['name'] ?? v['description']);
      if (t.isNotEmpty) out.add(Step(t, stepTimer(t)));
    }
  }
}

/// Erste Zahl eines Textes: „18,5 g“ → 18.5, „1.234 kcal“ → 1234
double? firstNumber(String s) {
  final n = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(s)?[0];
  if (n == null) return null;
  final thousands = RegExp(r'^[1-9]\d*[.,]\d{3}$').hasMatch(n);
  return double.tryParse(thousands ? n.replaceAll(RegExp('[.,]'), '') : n.replaceAll(',', '.'));
}

/// Kilokalorien aus „415 kcal“, „1736 kJ (415 kcal)“ oder nur „1736 kJ“
double? parseKcal(String s) {
  final t = s.toLowerCase();
  final before = RegExp(r'(\d[\d.,]*)\s*kcal').firstMatch(t);
  if (before != null) return firstNumber(before[1]!);
  final after = t.indexOf('kcal');
  if (after >= 0) return firstNumber(t.substring(after));
  final v = firstNumber(t);
  return v != null && t.contains('kj') ? (v / 4.184).roundToDouble() : v;
}

/// Nährwerte je Portion (schema.org). Angaben je 100 g passen nicht dazu und werden ausgelassen.
Nutrition? _nutrition(Object? v) {
  final n = v is List && v.isNotEmpty ? v.first : v;
  if (n is! Map) return null;
  if (RegExp(r'^100\s*(g|ml)', caseSensitive: false).hasMatch(_text(n['servingSize']))) return null;
  double? gram(String k) => firstNumber(_text(n[k]));
  final kcal = parseKcal(_text(n['calories']));
  final found = Nutrition(
    kcal: kcal == 0 ? null : kcal,
    protein: gram('proteinContent'),
    fat: gram('fatContent'),
    carbs: gram('carbohydrateContent'),
  );
  // Manche Seiten liefern lauter Nullen statt „keine Angabe“
  final zero = [found.kcal, found.protein, found.fat, found.carbs].every((x) => x == null || x == 0);
  return zero ? null : found;
}

ParsedPage _fromSchema(Map r) {
  final yields = r['recipeYield'] ?? r['yield'];
  double? servings;
  var unit = '';
  for (final y in yields is List ? yields : [yields]) {
    if (y == null) continue;
    final ing = parseIngredient(_text(y));
    final n = ing.amount;
    if (n == null || n <= 0 || n >= 1000) continue;
    servings ??= n;
    if (unit.isEmpty) {
      unit = [ing.unit, ing.food].where((s) => s.isNotEmpty && double.tryParse(s) == null).join(' ');
    }
  }
  final ingredients = _strings(
    r['recipeIngredient'] ?? r['ingredients'],
  ).map((l) => parseIngredient(l)).where((i) => i.food.isNotEmpty).toList();
  final steps = <Step>[];
  _steps(r['recipeInstructions'], steps);
  int? minutes(String k) => r[k] is String ? isoMinutes(r[k] as String) : null;
  final prep = minutes('prepTime');
  var cook = minutes('cookTime');
  if (cook == null && minutes('totalTime') != null) {
    final c = minutes('totalTime')! - (prep ?? 0);
    cook = c > 0 ? c : null;
  }
  final tags = <String>[];
  for (final t in [..._strings(r['keywords']), ..._strings(r['recipeCuisine'])]) {
    if (t.length <= 40 && !tags.any((x) => x.toLowerCase() == t.toLowerCase())) tags.add(t);
  }
  final cats = _strings(r['recipeCategory']);
  return ParsedPage(
    RecipeDraft(
      name: _text(r['name']),
      description: _text(r['description']),
      category: cats.isEmpty ? null : cats.first,
      servings: servings ?? 4,
      servingsUnit: unit,
      prepMinutes: prep,
      cookMinutes: cook,
      nutrition: _nutrition(r['nutrition']),
      ingredients: ingredients,
      steps: steps,
      tags: tags.take(12).toList(),
    ),
    _image(r['image']),
    ingredients.isNotEmpty && steps.isNotEmpty,
  );
}

String? _meta(String html, String property) {
  final m = RegExp(
    '<meta[^>]+property=["\']${RegExp.escape(property)}["\'][^>]*>',
    caseSensitive: false,
  ).firstMatch(html);
  if (m == null) return null;
  final c = RegExp(r'''content=(["'])(.*?)\1''', caseSensitive: false).firstMatch(m[0]!);
  return c == null ? null : decodeEntities(c[2]!);
}

const _entities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'frac12': '½',
  'frac14': '¼',
  'frac34': '¾',
  'deg': '°',
  'auml': 'ä',
  'ouml': 'ö',
  'uuml': 'ü',
  'Auml': 'Ä',
  'Ouml': 'Ö',
  'Uuml': 'Ü',
  'szlig': 'ß',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
};

String decodeEntities(String s) => s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z0-9]+);'), (m) {
  final n = m[1]!;
  int? code;
  if (n.startsWith('#x') || n.startsWith('#X')) {
    code = int.tryParse(n.substring(2), radix: 16);
  } else if (n.startsWith('#')) {
    code = int.tryParse(n.substring(1));
  }
  if (code != null && code > 0 && code < 0x110000) return String.fromCharCode(code);
  return _entities[n] ?? m[0]!;
});
