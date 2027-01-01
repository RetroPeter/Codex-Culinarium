import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/api.dart';
import '../core/models.dart';
import 'page_import.dart';
import 'shopping.dart';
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

  /// Kategorien angelegt (nur `to`), umbenannt oder gelöscht (nur `from`): noch nicht beim Server
  final _categoryChanges = <({String? from, String? to})>[];
  final _outbox = <PendingShopping>[];
  int _seq = 0;

  /// Feste Nummer der Datenbank des Servers und Kennung ihres Datenstands; die Kennung wechselt,
  /// wenn dort eine Sicherung zurückgespielt wurde
  String? _serverId;
  String? _epoch;

  /// Reihenfolge der Kategorien geändert, noch nicht beim Server
  bool _orderDirty = false;

  /// Bis 1.0.10 blieb ein geändertes Foto auf dem Gerät hängen und mit ihm das ganze Rezept
  bool _findLostPhotos = false;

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
  Future<int>? _flushing;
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
    var damaged = false;
    // Ein unlesbarer Eintrag darf die anderen nicht mitreißen
    void each(Object? list, void Function(Json entry) read) {
      for (final e in list as List? ?? const []) {
        try {
          read(e as Json);
        } catch (e) {
          debugPrint('Eintrag nicht lesbar: $e');
          damaged = true;
        }
      }
    }

    try {
      final raw = await _files.readDb();
      if (raw == null) return;
      final j = jsonDecode(raw) as Json;
      _seq = j['seq'] as int? ?? 0;
      _syncKey = j['sync_key'] as String?;
      _serverId = j['server_id'] as String?;
      _epoch = j['epoch'] as String?;
      _orderDirty = j['order_dirty'] == true;
      each(j['recipes'], (e) {
        final s = _Stored.fromJson(e);
        _recipes[s.recipe.id] = s;
      });
      each(j['plan'], (e) {
        final p = _StoredPlan.fromJson(e);
        _plan[p.entry.id] = p;
      });
      each(j['outbox'], (e) => _outbox.add(PendingShopping.fromJson(e)));
      _categoryOrder = [for (final c in j['category_order'] as List? ?? const []) c as String];
      each(j['category_changes'], (e) => _categoryChanges.add((from: e['from'] as String?, to: e['to'] as String?)));
      for (final e in (j['conflicts'] as Map? ?? const {}).entries) {
        final v = e.value as Json;
        _conflicts[e.key as String] = (v['server'] as Json?, v['version'] as int? ?? 0);
      }
      _findLostPhotos = (j['format'] as int? ?? 1) < 2;
    } catch (e) {
      debugPrint('Datenbestand nicht lesbar: $e');
      damaged = true;
    }
    if (damaged) await _files.keepDamagedDb();
    // Einmal alles vom Server holen: ersetzt Unlesbares und findet Fotos, die nie ankamen
    if (damaged || _findLostPhotos) _seq = 0;
    // Nur vor dem ersten Zugriff: ein offener Editor hat Fotos, die noch kein Rezept kennt
    if (!damaged) await _cleanImages();
  }

  String _encode() => jsonEncode({
    'format': _findLostPhotos ? 1 : 2,
    'seq': _seq,
    'sync_key': _syncKey,
    'server_id': _serverId,
    'epoch': _epoch,
    'order_dirty': _orderDirty,
    'recipes': [for (final s in _recipes.values) s.toJson()],
    'plan': [for (final s in _plan.values) s.toJson()],
    'conflicts': {
      for (final e in _conflicts.entries) e.key: {'server': e.value.$1, 'version': e.value.$2},
    },
    'category_order': _categoryOrder,
    'category_changes': [
      for (final c in _categoryChanges) {'from': c.from, 'to': c.to},
    ],
    'outbox': [for (final o in _outbox) o.toJson()],
  });

  /// Änderung: speichern (kurz verzögert, mehrere zusammen) und beim Server abgleichen
  void _changed({bool sync = true}) {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () => unawaited(_files.writeDb(_encode())));
    if (sync && _api != null) {
      _syncTimer?.cancel();
      _syncTimer = Timer(Duration(milliseconds: kIsWeb ? 300 : 1500), () async {
        // Ein laufender Abgleich kennt diese Änderung vielleicht noch nicht
        await _running;
        await this.sync();
      });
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

  /// Rezept anlegen oder ändern. [base] ist die Fassung, die im Editor geöffnet wurde: Kam seitdem
  /// eine neuere vom Server, entscheidet der Benutzer wie bei jedem anderen Konflikt.
  Future<Recipe> save(String? id, RecipeDraft d, {Recipe? base}) async {
    final uid = id ?? newId();
    final old = _recipes[uid];
    final r = d.toRecipe(uid, base: old?.recipe, now: _now);
    if (old == null) {
      _recipes[uid] = _Stored(r, dirty: true);
    } else {
      if (base != null && !_sameContent(base, old.recipe) && !_sameContent(r, old.recipe)) {
        _conflicts[uid] = (old.recipe.toJson(), old.version);
      }
      if (!_samePhotos(old.recipe, r)) old.imageOnServer = false;
      old
        ..recipe = r
        ..dirty = true
        ..deleted = false;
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
    _changeCategory((from: from, to: to));
    _rewrite((r) => r.category == from, (r) => r.copyWith(category: () => to));
  }

  void deleteCategory(String name) {
    _changeCategory((from: name, to: null));
    _rewrite((r) => r.category == name, (r) => r.copyWith(category: () => null));
  }

  void addCategory(String name) {
    _changeCategory((from: null, to: name));
    _changed();
  }

  void _changeCategory(({String? from, String? to}) change) {
    _categoryOrder = _applyCategory(_categoryOrder, change);
    if (_syncKey != null) _categoryChanges.add(change);
  }

  static List<String> _applyCategory(List<String> names, ({String? from, String? to}) change) =>
      {for (final n in names) ?(n == change.from ? change.to : n), if (change.from == null) ?change.to}.toList();

  /// Gilt für alle Geräte (Weboberfläche, andere Apps); ohne Verbindung bleibt sie vorgemerkt
  void orderCategories(List<String> names) {
    _categoryOrder = [...names, ..._categoryOrder.where((c) => !names.contains(c))];
    _orderDirty = _syncKey != null && _canEdit;
    _changed();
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
  List<(String food, String unit, double? amount, List<String> recipes)> planIngredients(String from, String to) =>
      sumIngredients([
        for (final e in plan(from, to))
          if (e.recipeId case final id?)
            if (recipe(id) case final r?) (r, (e.servings ?? r.servings) / (r.servings <= 0 ? 1 : r.servings)),
      ]);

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
    final (draft, complete, photo, failure) = await fetchRecipePage(url);
    if (photo != null) draft.image = await addImage(photo);
    return (draft, complete, failure);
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
      final (added, skipped) = await postGoods(target, items);
      return (added, skipped, 0);
    } on ApiException catch (e) {
      if (e.code != 'goodslist_unreachable') rethrow;
      _outbox.add(PendingShopping(items, _now));
      _changed(sync: false);
      return (0, 0, items.length);
    }
  }

  /// Gemerkte Einkäufe nachsenden. Läuft nie doppelt, sonst käme alles zweimal an.
  Future<int> flushShopping() => _flushing ??= _flushShopping().whenComplete(() => _flushing = null);

  Future<int> _flushShopping() async {
    final target = goodsTarget?.call();
    if (_outbox.isEmpty || target == null || !target.complete) return 0;
    var sent = 0;
    while (_outbox.isNotEmpty) {
      try {
        await postGoods(target, _outbox.first.items);
      } on ApiException {
        break;
      }
      sent += _outbox.removeAt(0).items.length;
      _changed(sync: false);
    }
    return sent;
  }

  // ---------------------------------------------------------------- Abgleich

  /// Verbindung zum Server (null = ohne Server). `key` = „Server|Konto“ (siehe `Session.syncKey`).
  void connect(Api? api, {String? key, bool canEdit = true}) {
    _api = api;
    _canEdit = canEdit;
    if (api == null) {
      syncState = SyncState.off;
      notifyListeners();
      return;
    }
    if (key != _syncKey) {
      _localIsNew(otherAccount: key?.split('|').first == _syncKey?.split('|').first);
      _serverId = null;
      _epoch = null;
      _syncKey = key;
    }
    unawaited(sync());
  }

  /// Alles Lokale gilt beim Server als neu: anderer Server, anderes Konto oder eine neue Datenbank.
  /// Nur Persönliches (Favorit, Bewertung, gekocht) bleibt beim alten Konto, wenn auf demselben
  /// Server das Konto wechselt.
  void _localIsNew({bool otherAccount = false}) {
    for (final s in _recipes.values) {
      if (otherAccount) {
        s.recipe = s.recipe.copyWith(
          favorite: false,
          wantToCook: false,
          rating: () => null,
          cookedCount: 0,
          lastCooked: () => null,
        );
      }
      s
        ..version = 0
        ..dirty = !s.deleted
        ..marksDirty = !otherAccount
        ..imageOnServer = false;
    }
    _recipes.removeWhere((_, s) => s.deleted);
    for (final p in _plan.values) {
      p.dirty = true;
    }
    _plan.removeWhere((_, p) => p.deleted);
    _conflicts.clear();
    _categoryChanges
      ..clear()
      ..addAll([for (final c in _categoryOrder) (from: null, to: c)]);
    _orderDirty = false;
    _seq = 0;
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

  /// Gleicher Inhalt, etwa nach einem Serverwechsel: dann gibt es nichts zu fragen.
  /// Der Server sortiert Schlagwörter, ihre Reihenfolge zählt also nicht.
  static bool _sameContent(Recipe a, Recipe b) {
    String content(Recipe r) => jsonEncode({
      ...r.contentJson(),
      'tags': [...r.tags]..sort(),
    });
    return content(a) == content(b);
  }

  /// Serverfassung lesen. Server vor 1.0.9 kennen keine Nährwerte: dann gelten die eigenen
  static Recipe _fromServer(Json server, Recipe? mine) =>
      Recipe.fromJson({'nutrition': mine?.nutrition?.toJson(), ...server});

  /// Serverfassung übernehmen (Persönliches bleibt, falls hier noch nicht abgeglichen)
  void _adopt(Json server, int version) {
    final old = _recipes[(server['uid'] ?? server['id']).toString()];
    final r = _fromServer(server, old?.recipe);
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
      await _followServer(api);
      await _pushImages(api);
      final refused = await _pushRecipes(api);
      // Erst danach: ein umbenanntes Rezept ist dann schon in der neuen Kategorie
      await _pushCategories(api);
      await _pushMarks(api);
      await _pushPlan(api);
      await _pull(api);
      await _downloadImages(api);
      await flushShopping();
      syncState = refused == null ? SyncState.idle : SyncState.error;
      lastSync = DateTime.now();
      lastError = refused;
    } on ApiException catch (e) {
      syncState = e.code == 'network' ? SyncState.offline : SyncState.error;
      lastError = e.code;
    } catch (e) {
      syncState = SyncState.error;
      lastError = e.toString();
    }
    _changed(sync: false);
  }

  /// Vor dem Hochladen: Ist es noch derselbe Datenstand? Hat der Server eine Sicherung
  /// zurückgespielt, gilt sein Stand ganz: Was dieses Gerät noch nicht hochgeladen hat, verfällt,
  /// und was der Server nicht mehr kennt, verschwindet auch hier. Eine andere Datenbank unter
  /// derselben Adresse (Server neu aufgesetzt) ist dagegen wie ein anderer Server: Hier bleibt
  /// alles und gilt dort als neu.
  Future<void> _followServer(Api api) async {
    final info = await api.get<Json>('/system');
    // Server vor 1.6.0 nennen beides nicht
    final (id, epoch) = (info['id'] as String?, info['sync_epoch'] as String?);
    if (epoch == null || epoch == _epoch) return;
    if (_epoch != null && id != _serverId) {
      _localIsNew();
    } else if (_epoch != null) {
      _conflicts.clear();
      _categoryChanges.clear();
      _orderDirty = false;
      _plan.clear();
      for (final s in _recipes.values) {
        s
          ..version = 0
          ..dirty = false
          ..deleted = false
          ..marksDirty = false
          ..force = false;
      }
      _seq = 0;
      await _pull(api);
      // Was in diesem Augenblick geändert wurde, bleibt als neue Änderung stehen
      _recipes.removeWhere((_, s) => s.version == 0 && !s.dirty);
    }
    _serverId = id;
    _epoch = epoch;
  }

  // Während eine Anfrage läuft, kann der Benutzer weiterarbeiten. Als erledigt gilt deshalb nur
  // genau die Fassung, die geschickt wurde; Neueres bleibt für den nächsten Abgleich vorgemerkt.

  Future<void> _pushImages(Api api) async {
    if (!LocalFiles.persistent || !_canEdit) return;
    for (final s in _recipes.values.toList()) {
      if (s.deleted || s.imageOnServer) continue;
      final sent = s.recipe;
      for (final name in _photosOf(sent)) {
        final bytes = await _files.readImage(name);
        if (bytes == null) continue;
        try {
          // Schon vorhandene nimmt der Server ohne Fehler an
          await api.upload<void>('/images/$name', bytes, contentType: 'image/jpeg', method: 'PUT');
        } on ApiException catch (e) {
          // Ein Foto, das der Server nicht nimmt, hält den Abgleich nicht auf; das Rezept meldet es
          if (e.status != 400 && e.status != 413) rethrow;
        }
      }
      s.imageOnServer = _samePhotos(s.recipe, sent);
    }
  }

  /// Liefert Grund und Rezept, falls der Server eines ablehnt; es bleibt vorgemerkt.
  Future<String?> _pushRecipes(Api api) async {
    if (!_canEdit) return null;
    String? refused;
    for (final s in _recipes.values.where((s) => s.dirty).toList()) {
      final sent = s.recipe;
      final id = sent.id;
      if (_conflicts.containsKey(id)) continue;
      final deleted = s.deleted;
      try {
        final r = await api.post<Json?>('/sync/recipe', {
          'uid': id,
          'base_version': s.version,
          'recipe': deleted ? null : sent.contentJson(),
          'force': s.force,
        });
        s.force = false;
        if (deleted) {
          // Inzwischen wieder gespeichert: gilt auf dem Server als neu
          if (s.deleted) {
            _recipes.remove(id);
          } else {
            s.version = 0;
          }
        } else {
          s.version = r?['version'] as int? ?? s.version;
          if (_recipes[id] == null) {
            // Neu angelegt und während des Hochladens gelöscht: die Löschung muss noch zum Server
            _recipes[id] = s..deleted = true;
          }
          s.dirty = s.deleted || !_sameContent(s.recipe, sent);
        }
      } on ApiException catch (e) {
        final server = e.data?['server'] as Json?;
        if (e.code == 'conflict') {
          final version = server?['version'] as int? ?? s.version;
          if (server != null && !s.deleted && _sameContent(_fromServer(server, s.recipe), s.recipe)) {
            _adopt(server, version);
          } else {
            _conflicts[id] = (server, version);
          }
        } else if (e.status == 400) {
          refused ??= '${e.code}: ${sent.name}';
          // Der Server hat ein Foto nicht (mehr): beim nächsten Abgleich neu hochladen
          if (e.code == 'invalid_image') s.imageOnServer = false;
        } else {
          rethrow;
        }
      }
    }
    return refused;
  }

  Future<void> _pushCategories(Api api) async {
    if (!_canEdit) {
      // Bearbeitungsrecht entzogen: Die eigene Reihenfolge geht nie hoch, es gilt die des Servers
      _orderDirty = false;
      return;
    }
    for (final c in _categoryChanges.toList()) {
      try {
        await api.post<void>('/sync/category', {'from': c.from, 'to': c.to});
      } on ApiException catch (e) {
        // Server vor 1.0.11: gilt bis zu seinem Update nur auf diesem Gerät
        if (e.status == 404) break;
        if (e.status != 400) rethrow;
      }
      _categoryChanges.remove(c);
    }
    if (!_orderDirty) return;
    final sent = _categoryOrder;
    final ids = {
      for (final c in await api.get<List<dynamic>>('/categories')) (c as Json)['name'] as String: c['id'] as int,
    };
    await api.put<void>('/categories', [for (final name in sent) ?ids[name]]);
    _orderDirty = !identical(sent, _categoryOrder);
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
        s.marksDirty = !identical(s.recipe, r);
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
      }
    }
  }

  Future<void> _pushPlan(Api api) async {
    for (final p in _plan.values.where((p) => p.dirty).toList()) {
      final sent = p.entry;
      final deleted = p.deleted;
      // Rezept noch nicht beim Server: später
      final rid = sent.recipeId;
      if (!deleted && rid != null && (_recipes[rid]?.version ?? 0) == 0) continue;
      try {
        await api.post<void>('/sync/plan', {'uid': sent.id, 'entry': deleted ? null : sent.syncJson()});
        if (deleted) {
          _plan.remove(sent.id);
        } else {
          p.dirty = p.deleted || !identical(p.entry, sent);
        }
      } on ApiException catch (e) {
        if (e.code == 'forbidden') {
          // Ohne Bearbeitungsrecht gilt der Plan des Servers: Ungesendetes verfällt, alles wird neu geholt
          _plan.clear();
          _seq = 0;
          return;
        }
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
      final there = _fromServer(server, local?.recipe);
      if (local != null && !local.deleted && _sameContent(there, local.recipe)) {
        _adopt(server, version);
        continue;
      }
      if (_findLostPhotos && local != null && local.version == version && !_samePhotos(there, local.recipe)) {
        local
          ..dirty = true
          ..imageOnServer = false;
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
        // Auch Plan-Einträge, die noch nicht beim Server sind: er nähme sie nie an
        _plan.removeWhere((_, p) => p.entry.recipeId == id);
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
    // Die Liste des Servers gilt, dazu das, was er noch nicht weiß
    if (!_orderDirty) {
      _categoryOrder = _categoryChanges.fold([
        for (final c in j['categories'] as List) (c as Json)['name'] as String,
      ], _applyCategory);
    }
    _seq = j['seq'] as int? ?? _seq;
    if (_findLostPhotos) {
      _findLostPhotos = false;
      _changed();
    }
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
  Future<void> _cleanImages() => _files.removeImagesExcept({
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
