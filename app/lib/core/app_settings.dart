import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/shopping.dart';
import 'server_url.dart';
import 'models.dart';
import 'repository.dart';

enum Appearance { system, light, dark }

enum ListMode { list, grid }

/// Einstellungen der App. Darstellung, Sprache, Wochenplan, Einkauf-Reiter und GoodsList gelten
/// für das Konto und werden über den Server mit den anderen Geräten abgeglichen (die letzte
/// Änderung gilt). Listenansicht und „Bildschirm anlassen“ gelten je Gerät.
/// Ohne Verbindung geänderte Werte merkt sich das Gerät und schickt sie beim nächsten Abgleich.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  final SharedPreferences _prefs;
  Repository? _repo;

  static Future<AppSettings> load() async => AppSettings._(await SharedPreferences.getInstance());

  static const _appearance = 'appearance';
  static const _language = 'language';
  static const _mealplan = 'mealplan';
  static const _shopping = 'shopping';
  static const _exactAsked = 'exact_alarm_asked';
  static const _listMode = 'list_mode';
  static const _wakelock = 'cook_wakelock';
  static const _goodsUrl = 'goods_url';
  static const _goodsCode = 'goods_code';
  static const _goodsAuthor = 'goods_author';
  static const _bought = 'bought';
  static const _pendingPrefs = 'pending_prefs';
  static const _pendingGoods = 'pending_goods';

  /// Nummer des Servers, mit dem GoodsList zuletzt abgeglichen wurde
  static const _goodsServer = 'goods_server';

  /// Zählt Änderungen an diesem Gerät: Eine Antwort des Servers, die älter ist, gilt nicht mehr
  int _edits = 0;

  Appearance get appearance =>
      Appearance.values.firstWhere((a) => a.name == _prefs.getString(_appearance), orElse: () => Appearance.system);

  /// null = Sprache des Geräts
  Locale? get locale => switch (_prefs.getString(_language)) {
    'de' => const Locale('de'),
    'en' => const Locale('en'),
    _ => null,
  };

  String get language => _prefs.getString(_language) ?? 'system';

  /// Wochenplan ein- oder ausblenden (Standard: an)
  bool get mealplan => _prefs.getBool(_mealplan) ?? true;

  /// Reiter „Einkauf“; „Einkaufen“ am Rezept bleibt, solange GoodsList eingerichtet ist
  bool get shoppingTab => _prefs.getBool(_shopping) ?? true;

  ListMode get listMode => _prefs.getString(_listMode) == 'grid' ? ListMode.grid : ListMode.list;

  /// Bildschirm im Kochmodus anlassen
  bool get keepScreenOn => _prefs.getBool(_wakelock) ?? true;

  /// GoodsList: Adresse (IP:Port reicht), Listen-ID, Name in der Liste
  String get goodsUrl => _prefs.getString(_goodsUrl) ?? '';
  String get goodsCode => _prefs.getString(_goodsCode) ?? '';
  String get goodsAuthor {
    final a = _prefs.getString(_goodsAuthor) ?? '';
    return a.trim().isEmpty ? 'Codex Culinarium' : a;
  }

  /// Abgehakte Zutaten der einfachen Einkaufsliste (ohne GoodsList), je Woche bzw. „Will ich kochen“.
  /// Nur auf diesem Gerät.
  Map<String, Set<String>> get _boughtAll {
    try {
      final j = jsonDecode(_prefs.getString(_bought) ?? '{}') as Map<String, dynamic>;
      return {
        for (final e in j.entries) e.key: {for (final k in e.value as List) k as String},
      };
    } catch (_) {
      return {};
    }
  }

  Set<String> bought(String scope) => _boughtAll[scope] ?? {};

  /// Speichert die Haken einer Liste; [keep] entscheidet, welche anderen Listen bleiben.
  Future<void> setBought(String scope, Set<String> keys, {bool Function(String scope)? keep}) async {
    final all = _boughtAll..removeWhere((k, _) => k != scope && keep != null && !keep(k));
    if (keys.isEmpty) {
      all.remove(scope);
    } else {
      all[scope] = keys;
    }
    await _prefs.setString(_bought, jsonEncode({for (final e in all.entries) e.key: e.value.toList()}));
  }

  GoodsTarget get goodsTarget => GoodsTarget(withScheme(goodsUrl), goodsCode.trim(), goodsAuthor);

  Future<void> setGoods({required String url, required String code, required String author}) async {
    await _prefs.setString(_goodsUrl, url.trim());
    await _prefs.setString(_goodsCode, code.trim());
    await _prefs.setString(_goodsAuthor, author.trim());
    await _prefs.setBool(_pendingGoods, true);
    _edits++;
    notifyListeners();
    // Abwarten: die Weboberfläche prüft die Liste gleich danach über den Server
    await _flush();
  }

  /// Beim Anmelden bzw. Abmelden
  Future<void> connect(Repository? repo) async {
    _repo = repo;
    await refresh();
  }

  /// Abgleich mit dem Konto: erst Gemerktes schicken, dann die Werte der anderen Geräte holen.
  Future<void> refresh() async {
    final repo = _repo;
    if (repo == null) return;
    await _flush();
    try {
      final edits = _edits;
      final p = await repo.preferences();
      final me = await repo.me();
      final server = await repo.serverId();
      // Währenddessen hier etwas umgestellt: Die Antworten sind überholt, der nächste Abgleich holt den Stand
      if (edits != _edits) return;
      final pending = _pending;
      var changed = false;
      for (final key in [_appearance, _language]) {
        if (p[key] is String && !pending.containsKey(key)) changed |= await _setString(key, p[key] as String);
      }
      for (final key in [_mealplan, _shopping]) {
        if (p[key] is bool && !pending.containsKey(key)) changed |= await _setBool(key, p[key] as bool);
      }
      if (!(_prefs.getBool(_pendingGoods) ?? false)) changed |= await _pullGoods(me, server);
      if (changed) notifyListeners();
    } catch (_) {
      // Ohne Verbindung bleiben die Werte des Geräts
    }
  }

  /// GoodsList vom Konto. Nur ein Gerät, das seine Werte mit diesem Server noch nie abgeglichen hat
  /// (auch: Server neu aufgesetzt), gibt sie einem leeren Konto mit. Sonst gilt das Konto, auch wenn
  /// dort nichts (mehr) steht: auf einem anderen Gerät gelöscht oder ein anderes Konto.
  Future<bool> _pullGoods(User me, String server) async {
    final url = me.goodslistUrl ?? '';
    final code = me.goodslistCode ?? '';
    final own = goodsUrl.isNotEmpty || goodsCode.isNotEmpty;
    if (url.isEmpty && code.isEmpty && own && _prefs.getString(_goodsServer) != server) {
      await _prefs.setBool(_pendingGoods, true);
      await _flush();
      return false;
    }
    await _prefs.setString(_goodsServer, server);
    var changed = await _setString(_goodsUrl, url);
    changed |= await _setString(_goodsCode, code);
    changed |= await _setString(_goodsAuthor, me.goodslistAuthor);
    return changed;
  }

  Future<bool> _setString(String key, String value) async {
    if (_prefs.getString(key) == value) return false;
    await _prefs.setString(key, value);
    return true;
  }

  Future<bool> _setBool(String key, bool value) async {
    if (_prefs.getBool(key) == value) return false;
    await _prefs.setBool(key, value);
    return true;
  }

  /// Noch nicht beim Server angekommene Änderungen
  Map<String, Object?> get _pending {
    try {
      return jsonDecode(_prefs.getString(_pendingPrefs) ?? '{}') as Map<String, Object?>;
    } catch (_) {
      return {};
    }
  }

  Future<void> _sync(Map<String, Object?> changes) async {
    _edits++;
    await _prefs.setString(_pendingPrefs, jsonEncode({..._pending, ...changes}));
    await _flush();
  }

  Future<void> _flush() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final pending = _pending;
      if (pending.isNotEmpty) {
        await repo.patchPreferences(pending);
        await _prefs.remove(_pendingPrefs);
      }
      if (_prefs.getBool(_pendingGoods) ?? false) {
        final server = await repo.serverId();
        await repo.updateMe(goodslistUrl: goodsUrl, goodslistCode: goodsCode, goodslistAuthor: goodsAuthor);
        await _prefs.remove(_pendingGoods);
        await _prefs.setString(_goodsServer, server);
      }
    } catch (_) {
      // Bleibt gemerkt bis zum nächsten Abgleich
    }
  }

  Future<void> setAppearance(Appearance a) async {
    await _prefs.setString(_appearance, a.name);
    notifyListeners();
    unawaited(_sync({'appearance': a.name}));
  }

  Future<void> setLanguage(String code) async {
    await _prefs.setString(_language, code);
    notifyListeners();
    unawaited(_sync({'language': code}));
  }

  Future<void> setMealplan(bool on) async {
    await _prefs.setBool(_mealplan, on);
    notifyListeners();
    unawaited(_sync({'mealplan': on}));
  }

  /// Einmal nach „Wecker und Erinnerungen“ gefragt (nur auf diesem Gerät)
  bool get exactAlarmAsked => _prefs.getBool(_exactAsked) ?? false;

  Future<void> setExactAlarmAsked() => _prefs.setBool(_exactAsked, true);

  Future<void> setShoppingTab(bool on) async {
    await _prefs.setBool(_shopping, on);
    notifyListeners();
    unawaited(_sync({'shopping': on}));
  }

  Future<void> setListMode(ListMode m) async {
    await _prefs.setString(_listMode, m.name);
    notifyListeners();
  }

  Future<void> setKeepScreenOn(bool on) async {
    await _prefs.setBool(_wakelock, on);
    notifyListeners();
  }
}
