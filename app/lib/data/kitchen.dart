import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/address.dart';
import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import 'recipe_parser.dart';
import 'storage.dart';

/// Rezept auf dem Gerät mit Abgleichsstand
class _Stored {
  _Stored(
    this.recipe, {
    this.version = 0,
    this.dirty = false,
    this.deleted = false,
    this.marksDirty = false,
    this.marksAt = 0,
    this.imageOnServer = false,
  });

  Recipe recipe;

  /// Version auf dem Server, auf der der lokale Stand beruht (0 = noch nie abgeglichen)
  int version;

  /// Inhalt geändert, noch nicht beim Server
  bool dirty;

  /// Gelöscht, Löschung noch nicht beim Server
  bool deleted;

  /// Favorit, Bewertung, gekocht … geändert
  bool marksDirty;

  /// Zeitpunkt der letzten persönlichen Änderung (für „neuere gewinnt“)
  int marksAt;

  /// Foto liegt schon auf dem Server
  bool imageOnServer;

  /// Nach Rückfrage „meine behalten“: beim nächsten Hochladen durchsetzen
  bool force = false;

  Json toJson() => {
    'recipe': recipe.toJson(),
    'version': version,
    'dirty': dirty,
    'deleted': deleted,
    'marks_dirty': marksDirty,
    'marks_at': marksAt,
    'image_on_server': imageOnServer,
    'force': force,
  };

  factory _Stored.fromJson(Json j) => _Stored(
    Recipe.fromJson(j['recipe'] as Json),
    version: j['version'] as int? ?? 0,
    dirty: j['dirty'] == true,
    deleted: j['deleted'] == true,
    marksDirty: j['marks_dirty'] == true,
    marksAt: j['marks_at'] as int? ?? 0,
    imageOnServer: j['image_on_server'] == true,
  )..force = j['force'] == true;
}

class _StoredPlan {
  _StoredPlan(this.entry, {this.dirty = false, this.deleted = false});

  PlanEntry entry;
  bool dirty;
  bool deleted;

  Json toJson() => {'entry': entry.toJson(), 'dirty': dirty, 'deleted': deleted};

  factory _StoredPlan.fromJson(Json j) =>
      _StoredPlan(PlanEntry.fromJson(j['entry'] as Json), dirty: j['dirty'] == true, deleted: j['deleted'] == true);
}

/// Einkauf, der noch an GoodsList muss
class PendingShopping {
  PendingShopping(this.items, this.createdAt);

  final List<(String, String)> items;
  final int createdAt;

  Json toJson() => {
    'items': [
      for (final (t, a) in items) [t, a],
    ],
    'created_at': createdAt,
  };

  factory PendingShopping.fromJson(Json j) => PendingShopping([
    for (final i in j['items'] as List) ((i as List)[0] as String, i[1] as String),
  ], j['created_at'] as int? ?? 0);
}

/// Ziel in GoodsList: Adresse, Listen-ID, Name in der Liste
class GoodsTarget {
  const GoodsTarget(this.url, this.code, this.author);

  final String url;
  final String code;
  final String author;

  bool get complete => url.isNotEmpty && code.isNotEmpty;
}

/// Ein Rezept, das auf Gerät und Server verschieden geändert wurde
class Conflict {
  Conflict(this.mine, this.server, this.serverVersion);

  /// Fassung auf dem Gerät (null = hier gelöscht)
  final Recipe? mine;

  /// Fassung auf dem Server (null = dort gelöscht)
  final Recipe? server;
  final int serverVersion;
}

enum SyncState { off, idle, running, offline, error }

/// Alle Rezepte, der Wochenplan und Persönliches – auf dem Gerät. Die Oberfläche arbeitet nur
/// hiermit; ist ein Server verbunden, gleicht [sync] im Hintergrund ab.
class Kitchen extends ChangeNotifier {
  Kitchen._(this._files);

  final LocalFiles _files;
  final _recipes = <String, _Stored>{};
  final _plan = <String, _StoredPlan>{};
  final _conflicts = <String, (Json?, int)>{};
  List<String> _categoryOrder = [];
  final _outbox = <PendingShopping>[];
  int _seq = 0;

  /// Server und Konto, mit dem zuletzt abgeglichen wurde
  String? _syncKey;

  Api? _api;
  bool _canEdit = true;
  SyncState syncState = SyncState.off;
  DateTime? lastSync;
  String? lastError;
  Timer? _saveTimer;
  Timer? _syncTimer;
  Future<void>? _running;
  GoodsTarget Function()? goodsTarget;

  static Future<Kitchen> open() async {
    final k = Kitchen._(await LocalFiles.open());
    await k._load();
    return k;
  }

  /// Bestand aus einer bestimmten Ablage (Tests)
  @visibleForTesting
  static Future<Kitchen> withFiles(LocalFiles files) async {
    final k = Kitchen._(files);
    await k._load();
    return k;
  }

  // ---------------------------------------------------------------- Speichern

  Future<void> _load() async {
    final raw = await _files.readDb();
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Json;
      for (final r in j['recipes'] as List? ?? const []) {
        final s = _Stored.fromJson(r as Json);
        _recipes[s.recipe.id] = s;
      }
      for (final p in j['plan'] as List? ?? const []) {
        final s = _StoredPlan.fromJson(p as Json);
        _plan[s.entry.id] = s;
      }
      for (final e in (j['conflicts'] as Map? ?? const {}).entries) {
        final v = e.value as Json;
        _conflicts[e.key as String] = (v['server'] as Json?, v['version'] as int? ?? 0);
      }
      _categoryOrder = [for (final c in j['category_order'] as List? ?? const []) c as String];
      for (final o in j['outbox'] as List? ?? const []) {
        _outbox.add(PendingShopping.fromJson(o as Json));
      }
      _seq = j['seq'] as int? ?? 0;
      _syncKey = j['sync_key'] as String?;
    } catch (e) {
      debugPrint('Datenbestand nicht lesbar: $e');
    }
  }

  String _encode() => jsonEncode({
    'format': 1,
    'seq': _seq,
    'sync_key': _syncKey,
    'recipes': [for (final s in _recipes.values) s.toJson()],
    'plan': [for (final s in _plan.values) s.toJson()],
    'conflicts': {
      for (final e in _conflicts.entries) e.key: {'server': e.value.$1, 'version': e.value.$2},
    },
    'category_order': _categoryOrder,
    'outbox': [for (final o in _outbox) o.toJson()],
  });

  /// Änderung: speichern (kurz verzögert, mehrere zusammen) und beim Server abgleichen
  void _changed({bool sync = true}) {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () => unawaited(_files.writeDb(_encode())));
    if (sync && _api != null) {
      _syncTimer?.cancel();
      _syncTimer = Timer(Duration(milliseconds: kIsWeb ? 300 : 1500), () => unawaited(this.sync()));
    }
  }

  /// Sofort speichern (z. B. beim Verlassen der App)
  Future<void> flush() async {
    _saveTimer?.cancel();
    await _files.writeDb(_encode());
  }

  static final _rnd = Random.secure();

  /// Neue Kennung für Rezepte und Plan-Einträge (128 Bit)
  static String newId() => List.generate(16, (_) => _rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  /// Name für ein neues Foto, im Format des Servers (22 Zeichen URL-sicheres Base64)
  static String newImageName() => base64Url.encode(List.generate(16, (_) => _rnd.nextInt(256))).replaceAll('=', '');

  static int get _now => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  // ---------------------------------------------------------------- Lesen

  /// Darf dieses Konto Rezepte ändern? Ohne Server immer.
  bool get canEdit => _api == null || _canEdit;

  List<Recipe> get recipes {
    final list = [
      for (final s in _recipes.values)
        if (!s.deleted) s.recipe,
    ];
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Recipe? recipe(String id) {
    final s = _recipes[id];
    return s == null || s.deleted ? null : s.recipe;
  }

  /// Kategorien in ihrer Reihenfolge: zuerst die festgelegte, dann neue alphabetisch
  List<String> get categories {
    final used = {for (final r in recipes) ?r.category};
    final out = [
      for (final c in _categoryOrder)
        if (used.contains(c)) c,
    ];
    final rest = used.where((c) => !out.contains(c)).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [...out, ...rest];
  }

  /// Alle Kategorien inkl. leerer aus der festgelegten Reihenfolge (für Auswahllisten)
  List<String> get allCategories {
    final c = [...categories];
    for (final x in _categoryOrder) {
      if (!c.contains(x)) c.add(x);
    }
    return c;
  }

  /// Schlagwörter mit Anzahl der Rezepte
  List<(String, int)> get tags {
    final count = <String, int>{};
    for (final r in recipes) {
      for (final t in r.tags) {
        count[t] = (count[t] ?? 0) + 1;
      }
    }
    return count.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()));
  }

  static String _fold(String s) => s
      .toLowerCase()
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp('[éèê]'), 'e')
      .replaceAll(RegExp('[áàâ]'), 'a');

  /// Suche in Name, Beschreibung, Zutaten und Schlagwörtern; alle Wörter müssen vorkommen,
  /// auch mitten im Wort („suppe“ findet „Kürbissuppe“).
  Set<String> search(String query) {
    final words = _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return {for (final r in recipes) r.id};
    return {
      for (final r in recipes)
        if (() {
          final hay = _fold(
            [r.name, r.description, r.category ?? '', ...r.tags, for (final i in r.ingredients) i.food].join(' '),
          );
          return words.every(hay.contains);
        }())
          r.id,
    };
  }

  // ---------------------------------------------------------------- Ändern

  Future<Recipe> save(String? id, RecipeDraft d) async {
    final uid = id ?? newId();
    final old = _recipes[uid];
    final r = d.toRecipe(uid, base: old?.recipe, now: _now);
    if (old == null) {
      _recipes[uid] = _Stored(r, dirty: true);
    } else {
      old
        ..recipe = r
        ..dirty = true
        ..deleted = false;
      if (!_samePhotos(old.recipe, r)) old.imageOnServer = false;
    }
    if (r.category != null && !_categoryOrder.contains(r.category)) _categoryOrder.add(r.category!);
    _changed();
    return r;
  }

  void delete(String id) {
    final s = _recipes[id];
    if (s == null) return;
    if (s.version == 0) {
      _recipes.remove(id);
    } else {
      s
        ..deleted = true
        ..dirty = true;
    }
    // Plan-Einträge des Rezepts verschwinden mit
    for (final p in _plan.values.where((p) => p.entry.recipeId == id).toList()) {
      _removePlan(p.entry.id);
    }
    _conflicts.remove(id);
    _changed();
  }

  void mark(String id, {bool? favorite, bool? wantToCook, int? rating}) {
    final s = _recipes[id];
    if (s == null) return;
    s.recipe = s.recipe.copyWith(
      favorite: favorite,
      wantToCook: wantToCook,
      rating: rating == null ? null : () => rating == 0 ? null : rating,
    );
    s
      ..marksDirty = true
      ..marksAt = _now;
    _changed();
  }

  void cooked(String id) {
    final s = _recipes[id];
    if (s == null) return;
    s.recipe = s.recipe.copyWith(cookedCount: s.recipe.cookedCount + 1, lastCooked: () => _now, wantToCook: false);
    s
      ..marksDirty = true
      ..marksAt = _now;
    _changed();
  }

  /// Ändert Kategorie bzw. Schlagwörter vieler Rezepte (Umbenennen, Löschen)
  void _rewrite(bool Function(Recipe) match, Recipe Function(Recipe) change) {
    for (final s in _recipes.values) {
      if (s.deleted || !match(s.recipe)) continue;
      s.recipe = change(s.recipe).copyWith(updatedAt: _now);
      s.dirty = true;
    }
    _changed();
  }

  void renameCategory(String from, String to) {
    _categoryOrder = [for (final c in _categoryOrder) c == from ? to : c];
    _rewrite((r) => r.category == from, (r) => r.copyWith(category: () => to));
  }

  void deleteCategory(String name) {
    _categoryOrder.remove(name);
    _rewrite((r) => r.category == name, (r) => r.copyWith(category: () => null));
  }

  void addCategory(String name) {
    if (!_categoryOrder.contains(name)) _categoryOrder.add(name);
    _changed(sync: false);
  }

  void orderCategories(List<String> names) {
    _categoryOrder = [...names, ..._categoryOrder.where((c) => !names.contains(c))];
    _changed(sync: false);
  }

  /// Umbenennen; gibt es den neuen Namen schon, werden beide zusammengeführt
  void renameTag(String from, String to) => _rewrite((r) => r.tags.contains(from), (r) {
    final tags = <String>[];
    for (final t in r.tags) {
      final n = t == from ? to : t;
      if (!tags.any((x) => x.toLowerCase() == n.toLowerCase())) tags.add(n);
    }
    return r.copyWith(tags: tags);
  });

  void deleteTag(String name) => _rewrite(
    (r) => r.tags.contains(name),
    (r) => r.copyWith(
      tags: [
        for (final t in r.tags)
          if (t != name) t,
      ],
    ),
  );

  // ---------------------------------------------------------------- Wochenplan

  List<PlanEntry> plan(String from, String to) {
    final list = [
      for (final p in _plan.values)
        if (!p.deleted && p.entry.day.compareTo(from) >= 0 && p.entry.day.compareTo(to) <= 0) p.entry,
    ];
    list.sort((a, b) {
      final d = a.day.compareTo(b.day);
      if (d != 0) return d;
      final m = a.meal.index.compareTo(b.meal.index);
      return m != 0 ? m : a.position.compareTo(b.position);
    });
    return list;
  }

  void addToPlan({required String day, required Meal meal, String? recipeId, String note = '', double? servings}) {
    final position = _plan.values.where((p) => p.entry.day == day && p.entry.meal == meal).length;
    final e = PlanEntry(
      id: newId(),
      day: day,
      meal: meal,
      recipeId: recipeId,
      note: note,
      servings: servings,
      position: position,
      updatedAt: _now,
    );
    _plan[e.id] = _StoredPlan(e, dirty: true);
    _changed();
  }

  void updatePlan(String id, {String? day, Meal? meal, double? servings, String? note}) {
    final p = _plan[id];
    if (p == null) return;
    p
      ..entry = p.entry.copyWith(day: day, meal: meal, servings: servings, note: note, updatedAt: _now)
      ..dirty = true;
    _changed();
  }

  void _removePlan(String id) {
    final p = _plan[id];
    if (p == null) return;
    p
      ..deleted = true
      ..dirty = true;
  }

  void removePlan(String id) {
    _removePlan(id);
    _changed();
  }

  /// Zutaten der geplanten Rezepte, nach Portionen umgerechnet und zusammengezählt
  List<(String food, String unit, double? amount, List<String> recipes)> planIngredients(String from, String to) {
    final rows = <(String, String), (String, double?, bool, List<String>)>{};
    for (final e in plan(from, to)) {
      final r = e.recipeId == null ? null : recipe(e.recipeId!);
      if (r == null) continue;
      final factor = (e.servings ?? r.servings) / (r.servings <= 0 ? 1 : r.servings);
      for (final i in r.ingredients) {
        final key = (i.food.toLowerCase(), i.unit);
        final old = rows[key];
        final a = i.amount == null ? null : i.amount! * factor;
        final unknown = (old?.$3 ?? false) || a == null;
        final sum = unknown ? null : (old?.$2 ?? 0) + a;
        final names = [...?old?.$4];
        if (!names.contains(r.name)) names.add(r.name);
        rows[key] = (old?.$1 ?? i.food, sum, unknown, names);
      }
    }
    return [for (final e in rows.entries) (e.value.$1, e.key.$2, e.value.$2, e.value.$4)];
  }

  // ---------------------------------------------------------------- Fotos

  /// Lokaler Pfad eines Fotos (nur App)
  String? imagePath(String name) => _files.imagePath(name);

  String? imageUrl(String name, {bool thumb = false}) =>
      _api == null ? null : '${_api!.origin}/images/$name${thumb ? '_t' : ''}.jpg';

  /// Bytes eines Fotos: vom Gerät oder vom Server (z. B. zum Drucken)
  Future<List<int>?> imageBytes(String name) async {
    if (LocalFiles.persistent) {
      final local = await _files.readImage(name);
      if (local != null) return local;
    }
    final url = imageUrl(name);
    if (url == null) return null;
    try {
      return (await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes))).data;
    } on DioException {
      return null;
    }
  }

  /// Neues Foto: in der App lokal (Abgleich lädt es hoch), im Browser direkt zum Server
  Future<String> addImage(List<int> bytes) async {
    if (!LocalFiles.persistent) {
      final r = await _api!.upload<Json>('/images', bytes, contentType: 'image/jpeg');
      return r['image'] as String;
    }
    final name = newImageName();
    await _files.saveImage(name, bytes);
    return name;
  }

  // ---------------------------------------------------------------- Import

  /// Rezept aus einem Link. In der App direkt (auch ohne Server), im Browser über den Server.
  /// Liefert den Entwurf, ob er vollständig ist, und den Grund, falls ein vorhandenes Foto
  /// nicht geladen werden konnte.
  Future<(RecipeDraft, bool, String?)> importUrl(String url) async {
    if (!LocalFiles.persistent) {
      final j = await _api!.post<Json>('/import/url', {'url': url});
      return (RecipeDraft.fromJson(j), j['complete'] == true, null);
    }
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 25),
        headers: {'User-Agent': _browserAgent, 'Accept-Language': 'de,en;q=0.8'},
      ),
    );
    final Response<String> page;
    try {
      page = await dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          headers: {'Accept': 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8'},
        ),
      );
    } on DioException catch (e) {
      throw ApiException(e.response == null ? 'unreachable' : 'page_error');
    }
    final parsed = parsePage(page.data ?? '', page.realUri);
    if (parsed == null) throw ApiException('no_recipe_found');
    String? failure;
    for (final img in parsed.images) {
      final (bytes, reason) = await _fetchImage(dio, img, page.realUri.toString());
      if (bytes != null) {
        parsed.draft.image = await addImage(bytes);
        failure = null;
        break;
      }
      failure ??= reason;
    }
    return (parsed.draft, parsed.complete, failure);
  }

  static const _browserAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';

  /// Lädt ein Foto wie ein Browser. Liefert die Bytes oder den Grund des Fehlschlags.
  Future<(List<int>?, String)> _fetchImage(Dio dio, String url, String referer) async {
    try {
      final r = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          // Ohne AVIF: das kann Flutter auf Android nicht anzeigen
          headers: {'Accept': 'image/jpeg,image/png,image/webp,image/gif;q=0.9,*/*;q=0.5', 'Referer': referer},
        ),
      );
      final bytes = r.data;
      if (bytes == null || bytes.isEmpty) return (null, '0 B');
      if (bytes.length > 25 * 1024 * 1024) return (null, '> 25 MB');
      final format = imageFormat(bytes);
      if (format == null) return (null, r.headers.value('content-type') ?? '?');
      if (format == 'avif') return (null, 'AVIF');
      return (bytes, '');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      return (null, status != null ? 'HTTP $status' : e.type.name);
    } catch (e) {
      return (null, e.runtimeType.toString());
    }
  }

  // ---------------------------------------------------------------- Einkaufen

  int get pendingShopping => _outbox.fold(0, (n, o) => n + o.items.length);

  /// Zutaten an GoodsList. Ohne Verbindung merkt sich die App sie und schickt sie nach.
  /// Liefert (hinzugefügt, schon auf der Liste, gemerkt).
  Future<(int, int, int)> sendToShopping(List<(String, String)> items) async {
    if (!LocalFiles.persistent) {
      final r = await _api!.post<Json>('/shopping', {
        'items': [
          for (final (t, a) in items) {'text': t, 'amount': a},
        ],
      });
      return (r['added'] as int? ?? 0, r['skipped'] as int? ?? 0, 0);
    }
    final target = goodsTarget?.call();
    if (target == null || !target.complete) throw ApiException('goodslist_not_configured');
    try {
      final (added, skipped) = await _postGoods(target, items);
      return (added, skipped, 0);
    } on ApiException catch (e) {
      if (e.code != 'goodslist_unreachable') rethrow;
      _outbox.add(PendingShopping(items, _now));
      _changed(sync: false);
      return (0, 0, items.length);
    }
  }

  Future<(int, int)> _postGoods(GoodsTarget t, List<(String, String)> items) async {
    await requireGoodsList(t.url);
    final dio = Dio(
      BaseOptions(
        baseUrl: t.url.replaceAll(RegExp(r'/+$'), ''),
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'X-GoodsList-List': t.code},
        followRedirects: false,
      ),
    );
    var added = 0;
    var skipped = 0;
    for (final (text, amount) in items) {
      final clean = text.trim();
      if (clean.isEmpty) continue;
      final a = amount.trim();
      final body = <String, Object>{
        'text': _cut(a.length > 20 ? '$a $clean' : clean, 200),
        'single': true,
        'author': _cut(t.author, 40),
        if (a.isNotEmpty && a.length <= 20) 'amount': a,
      };
      try {
        final r = await dio.post<Json>('/items', data: body);
        added += (r.data?['created'] as List?)?.length ?? 0;
        skipped += r.data?['skipped'] as int? ?? 0;
      } on DioException catch (e) {
        final s = e.response?.statusCode;
        if (s == 404) throw ApiException('goodslist_list_not_found');
        if (s == 429) throw ApiException('goodslist_busy');
        throw ApiException('goodslist_unreachable');
      }
    }
    return (added, skipped);
  }

  static String _cut(String s, int max) => s.length <= max ? s : s.substring(0, max);

  /// Gemerkte Einkäufe nachsenden
  Future<int> flushShopping() async {
    final target = goodsTarget?.call();
    if (_outbox.isEmpty || target == null || !target.complete) return 0;
    var sent = 0;
    while (_outbox.isNotEmpty) {
      try {
        await _postGoods(target, _outbox.first.items);
      } on ApiException {
        break;
      }
      sent += _outbox.removeAt(0).items.length;
      _changed(sync: false);
    }
    return sent;
  }

  // ---------------------------------------------------------------- Abgleich

  /// Verbindung zum Server (null = ohne Server). `key` = Server und Konto.
  void connect(Api? api, {String? key, bool canEdit = true}) {
    _api = api;
    _canEdit = canEdit;
    if (api == null) {
      syncState = SyncState.off;
      notifyListeners();
      return;
    }
    if (key != _syncKey) {
      // Anderer Server oder anderes Konto: alles Lokale gilt dort als neu
      for (final s in _recipes.values) {
        s
          ..version = 0
          ..dirty = !s.deleted
          ..marksDirty = true
          ..imageOnServer = false;
      }
      _recipes.removeWhere((_, s) => s.deleted);
      for (final p in _plan.values) {
        p.dirty = true;
      }
      _plan.removeWhere((_, p) => p.deleted);
      _conflicts.clear();
      _seq = 0;
      _syncKey = key;
    }
    unawaited(sync());
  }

  Map<String, Conflict> get conflicts => {
    for (final e in _conflicts.entries)
      e.key: Conflict(recipe(e.key), e.value.$1 == null ? null : Recipe.fromJson(e.value.$1!), e.value.$2),
  };

  /// Nach Rückfrage: eigene Fassung behalten oder die des Servers übernehmen
  Future<void> resolve(String id, {required bool keepMine}) async {
    final c = _conflicts.remove(id);
    if (c == null) return;
    final s = _recipes[id];
    if (keepMine) {
      if (s != null) {
        s
          ..version = c.$2
          ..dirty = true
          ..force = true;
      }
    } else if (c.$1 == null) {
      _recipes.remove(id);
    } else {
      _adopt(c.$1!, c.$2);
    }
    _changed();
  }

  /// Gleicher Inhalt hier und dort, etwa nach einem Serverwechsel: dann gibt es nichts zu fragen
  static bool _sameContent(Json? server, Recipe mine) {
    if (server == null) return false;
    final there = Recipe.fromJson({'nutrition': mine.nutrition?.toJson(), ...server});
    return jsonEncode(there.contentJson()) == jsonEncode(mine.contentJson());
  }

  /// Serverfassung übernehmen (Persönliches bleibt, falls hier noch nicht abgeglichen)
  void _adopt(Json server, int version) {
    final old = _recipes[(server['uid'] ?? server['id']).toString()];
    // Server vor 1.0.9 kennen keine Nährwerte: die eigenen behalten
    final r = Recipe.fromJson(
      server.containsKey('nutrition') ? server : {...server, 'nutrition': old?.recipe.nutrition?.toJson()},
    );
    final keepMarks = old != null && old.marksDirty;
    final merged = keepMarks
        ? Recipe.fromJson({
            ...r.toJson(),
            'favorite': old.recipe.favorite,
            'want_to_cook': old.recipe.wantToCook,
            'rating': old.recipe.rating,
            'cooked_count': old.recipe.cookedCount,
            'last_cooked': old.recipe.lastCooked,
          })
        : r;
    _recipes[r.id] = _Stored(
      merged,
      version: version,
      marksDirty: keepMarks,
      marksAt: old?.marksAt ?? 0,
      imageOnServer: true,
    );
    if (r.category != null && !_categoryOrder.contains(r.category)) _categoryOrder.add(r.category!);
  }

  /// Gleicht mit dem Server ab: erst Eigenes hoch, dann Neues herunter. Läuft nie doppelt.
  Future<void> sync() => _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    final api = _api;
    if (api == null) return;
    syncState = SyncState.running;
    notifyListeners();
    try {
      await _pushImages(api);
      await _pushRecipes(api);
      await _pushMarks(api);
      await _pushPlan(api);
      await _pull(api);
      await _downloadImages(api);
      await flushShopping();
      syncState = SyncState.idle;
      lastSync = DateTime.now();
      lastError = null;
    } on ApiException catch (e) {
      syncState = e.code == 'network' ? SyncState.offline : SyncState.error;
      lastError = e.code;
    } catch (e) {
      syncState = SyncState.error;
      lastError = e.toString();
    }
    _changed(sync: false);
  }

  Future<void> _pushImages(Api api) async {
    if (!LocalFiles.persistent || !_canEdit) return;
    for (final s in _recipes.values) {
      if (s.deleted || s.imageOnServer) continue;
      for (final name in _photosOf(s.recipe)) {
        final bytes = await _files.readImage(name);
        if (bytes == null) continue;
        // Schon vorhandene nimmt der Server ohne Fehler an
        await api.upload<void>('/images/$name', bytes, contentType: 'image/jpeg', method: 'PUT');
      }
      s.imageOnServer = true;
    }
  }

  Future<void> _pushRecipes(Api api) async {
    if (!_canEdit) return;
    for (final s in _recipes.values.where((s) => s.dirty).toList()) {
      final id = s.recipe.id;
      if (_conflicts.containsKey(id)) continue;
      final force = s.force;
      try {
        final r = await api.post<Json?>('/sync/recipe', {
          'uid': id,
          'base_version': s.version,
          'recipe': s.deleted ? null : s.recipe.contentJson(),
          'force': force,
        });
        s.force = false;
        if (s.deleted) {
          _recipes.remove(id);
        } else {
          s
            ..version = r?['version'] as int? ?? s.version
            ..dirty = false;
        }
      } on ApiException catch (e) {
        final server = e.data?['server'] as Json?;
        if (e.code == 'conflict' && !s.deleted && _sameContent(server, s.recipe)) {
          _adopt(server!, server['version'] as int? ?? s.version);
        } else if (e.code == 'conflict') {
          _conflicts[id] = (server, server?['version'] as int? ?? s.version);
        } else if (e.status == 400) {
          // Der Server lehnt den Inhalt ab: nicht endlos neu versuchen, aber hier behalten
          s.dirty = false;
          lastError = e.code;
        } else {
          rethrow;
        }
      }
    }
  }

  Future<void> _pushMarks(Api api) async {
    for (final s in _recipes.values.where((s) => s.marksDirty && !s.deleted && s.version > 0).toList()) {
      final r = s.recipe;
      try {
        await api.post<void>('/sync/mark', {
          'recipe_uid': r.id,
          'favorite': r.favorite,
          'want_to_cook': r.wantToCook,
          'rating': r.rating,
          'cooked_count': r.cookedCount,
          'last_cooked': r.lastCooked,
          'updated_at': s.marksAt == 0 ? r.updatedAt : s.marksAt,
        });
        s.marksDirty = false;
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
      }
    }
  }

  Future<void> _pushPlan(Api api) async {
    for (final p in _plan.values.where((p) => p.dirty).toList()) {
      // Rezept noch nicht beim Server: später
      final rid = p.entry.recipeId;
      if (!p.deleted && rid != null && (_recipes[rid]?.version ?? 0) == 0) continue;
      try {
        await api.post<void>('/sync/plan', {'uid': p.entry.id, 'entry': p.deleted ? null : p.entry.syncJson()});
        if (p.deleted) {
          _plan.remove(p.entry.id);
        } else {
          p.dirty = false;
        }
      } on ApiException catch (e) {
        if (e.status != 404 && e.status != 400) rethrow;
      }
    }
  }

  Future<void> _pull(Api api) async {
    final j = await api.get<Json>('/sync', {'since': _seq});
    for (final raw in j['recipes'] as List) {
      final server = raw as Json;
      final id = server['uid'] as String;
      final version = server['version'] as int? ?? 1;
      final local = _recipes[id];
      if (local != null && !local.deleted && _sameContent(server, local.recipe)) {
        _adopt(server, version);
        continue;
      }
      if (local != null && local.dirty && local.version != version) {
        // Hier und dort geändert: nachfragen
        _conflicts[id] = (server, version);
        continue;
      }
      if (local != null && local.dirty) continue;
      _adopt(server, version);
    }
    for (final id in (j['deleted_recipes'] as List).cast<String>()) {
      final local = _recipes[id];
      if (local == null) continue;
      if (local.dirty && !local.deleted) {
        _conflicts[id] = (null, local.version);
      } else {
        _recipes.remove(id);
      }
    }
    for (final raw in j['plan'] as List) {
      final e = PlanEntry.fromJson(raw as Json);
      final local = _plan[e.id];
      if (local != null && local.dirty) continue;
      _plan[e.id] = _StoredPlan(e);
    }
    for (final id in (j['deleted_plan'] as List).cast<String>()) {
      if (_plan[id]?.dirty != true) _plan.remove(id);
    }
    for (final raw in j['marks'] as List) {
      final m = raw as Json;
      final s = _recipes[m['recipe_uid'] as String];
      if (s == null || s.marksDirty) continue;
      s.recipe = s.recipe.copyWith(
        favorite: m['favorite'] == true,
        wantToCook: m['want_to_cook'] == true,
        rating: () => m['rating'] as int?,
        cookedCount: m['cooked_count'] as int? ?? 0,
        lastCooked: () => m['last_cooked'] as int?,
      );
    }
    final serverOrder = [for (final c in j['categories'] as List) (c as Json)['name'] as String];
    _categoryOrder = [...serverOrder, ..._categoryOrder.where((c) => !serverOrder.contains(c))];
    _seq = j['seq'] as int? ?? _seq;
  }

  Future<void> _downloadImages(Api api) async {
    if (!LocalFiles.persistent) return;
    for (final s in _recipes.values.toList()) {
      if (s.deleted) continue;
      for (final name in _photosOf(s.recipe)) {
        if (_files.hasImage(name)) continue;
        try {
          final bytes = await Dio().get<List<int>>(
            '${api.origin}/images/$name.jpg',
            options: Options(responseType: ResponseType.bytes),
          );
          if (bytes.data != null) await _files.saveImage(name, bytes.data!);
        } on DioException {
          // Später erneut
        }
      }
    }
  }

  /// Nicht mehr benutzte Fotos auf dem Gerät entfernen
  Future<void> cleanImages() => _files.removeImagesExcept({
    for (final s in _recipes.values) ..._photosOf(s.recipe),
    for (final c in _conflicts.values) ...[
      ?c.$1?['image'] as String?,
      for (final p in c.$1?['photos'] as List? ?? const []) p as String,
    ],
  });

  /// Titelbild und weitere Fotos eines Rezepts
  static List<String> _photosOf(Recipe r) => [?r.image, ...r.photos];

  static bool _samePhotos(Recipe a, Recipe b) => listEquals(_photosOf(a), _photosOf(b));

  // ---------------------------------------------------------------- Datei-Sicherung ohne Server

  /// Alle Rezepte als Datei im Format des Servers (mit Fotos)
  Future<List<int>> exportAll() async {
    final list = <Json>[];
    for (final r in recipes) {
      final bytes = r.image == null ? null : await _files.readImage(r.image!);
      final photos = [for (final p in r.photos) ?await _files.readImage(p)];
      list.add({
        ...r.contentJson(),
        'image': null,
        'photos': const <String>[],
        if (bytes != null) 'image_data': base64Encode(bytes),
        if (photos.isNotEmpty) 'photos_data': [for (final b in photos) base64Encode(b)],
      });
    }
    return utf8.encode(jsonEncode({'format': 'codex-culinarium', 'version': 1, 'exported_at': _now, 'recipes': list}));
  }

  /// Liest eine Sicherung ein; gleiche Namen werden übersprungen. Liefert (eingelesen, übersprungen).
  Future<(int, int)> importAll(List<int> bytes) async {
    final Json j;
    try {
      j = jsonDecode(utf8.decode(bytes)) as Json;
    } catch (_) {
      throw ApiException('invalid_file');
    }
    if (j['format'] != 'codex-culinarium') throw ApiException('invalid_file');
    final names = {for (final r in recipes) r.name.toLowerCase()};
    var imported = 0;
    var skipped = 0;
    for (final raw in j['recipes'] as List) {
      final m = raw as Json;
      final d = RecipeDraft.fromJson(m);
      if (d.name.trim().isEmpty || names.contains(d.name.trim().toLowerCase())) {
        skipped++;
        continue;
      }
      final data = m['image_data'] as String?;
      d.image = data == null ? null : await addImage(base64Decode(data));
      d.photos = [for (final p in m['photos_data'] as List? ?? const []) await addImage(base64Decode(p as String))];
      await save(null, d);
      names.add(d.name.trim().toLowerCase());
      imported++;
    }
    return (imported, skipped);
  }
}

/// Kurzform für die Anzeige von Mengen in der Einkaufsliste
String shopAmount(double? amount, String unit, String decimal) =>
    amount == null ? unit : '${formatAmount(amount, unit, decimal: decimal)} $unit'.trim();

/// Erkennt das Bildformat an den ersten Bytes; null, wenn es kein Bild ist.
String? imageFormat(List<int> b) {
  bool at(int i, List<int> sig) {
    if (b.length < i + sig.length) return false;
    for (var k = 0; k < sig.length; k++) {
      if (b[i + k] != sig[k]) return false;
    }
    return true;
  }

  if (at(0, [0xFF, 0xD8, 0xFF])) return 'jpeg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (at(0, [0x47, 0x49, 0x46, 0x38])) return 'gif';
  if (at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50])) return 'webp';
  if (at(4, [0x66, 0x74, 0x79, 0x70]) && (at(8, 'avif'.codeUnits) || at(8, 'avis'.codeUnits))) return 'avif';
  return null;
}
