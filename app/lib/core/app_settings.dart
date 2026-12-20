import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/kitchen.dart';
import 'models.dart';
import 'repository.dart';

enum Appearance { system, light, dark }

enum ListMode { list, grid }

/// Einstellungen der App. Darstellung, Sprache und Wochenplan gelten für das Konto und werden
/// über den Server mit den anderen Geräten abgeglichen; die Listenansicht gilt je Gerät.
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
    notifyListeners();
    // Am Server ablegen, damit die Weboberfläche dieselbe Liste nutzt
    final repo = _repo;
    if (repo != null) {
      unawaited(
        repo
            .updateMe(goodslistUrl: url.trim(), goodslistCode: code.trim(), goodslistAuthor: author.trim())
            .then((_) {}, onError: (_) {}),
      );
    }
  }

  /// Beim Anmelden: Werte des Kontos vom Server holen.
  Future<void> connect(Repository? repo, [User? user]) async {
    _repo = repo;
    if (repo == null) return;
    // GoodsList vom Konto übernehmen, wenn auf dem Gerät noch nichts steht
    if (user != null && goodsCode.isEmpty && (user.goodslistCode ?? '').isNotEmpty) {
      await _prefs.setString(_goodsCode, user.goodslistCode!);
      await _prefs.setString(_goodsUrl, user.goodslistUrl ?? '');
      await _prefs.setString(_goodsAuthor, user.goodslistAuthor);
      notifyListeners();
    }
    try {
      final p = await repo.preferences();
      var changed = false;
      if (p['appearance'] is String) {
        changed |= await _set(_appearance, p['appearance'] as String);
      }
      if (p['language'] is String) {
        changed |= await _set(_language, p['language'] as String);
      }
      if (p['mealplan'] is bool && p['mealplan'] != mealplan) {
        await _prefs.setBool(_mealplan, p['mealplan'] as bool);
        changed = true;
      }
      if (p['shopping'] is bool && p['shopping'] != shoppingTab) {
        await _prefs.setBool(_shopping, p['shopping'] as bool);
        changed = true;
      }
      if (changed) notifyListeners();
    } catch (_) {
      // Ohne Server bleiben die Werte des Geräts
    }
  }

  Future<bool> _set(String key, String value) async {
    if (_prefs.getString(key) == value) return false;
    await _prefs.setString(key, value);
    return true;
  }

  void _sync(Map<String, Object?> changes) {
    final repo = _repo;
    if (repo == null) return;
    unawaited(repo.patchPreferences(changes).catchError((_) {}));
  }

  Future<void> setAppearance(Appearance a) async {
    await _prefs.setString(_appearance, a.name);
    notifyListeners();
    _sync({'appearance': a.name});
  }

  Future<void> setLanguage(String code) async {
    await _prefs.setString(_language, code);
    notifyListeners();
    _sync({'language': code});
  }

  Future<void> setMealplan(bool on) async {
    await _prefs.setBool(_mealplan, on);
    notifyListeners();
    _sync({'mealplan': on});
  }

  /// Einmal nach „Wecker und Erinnerungen“ gefragt (nur auf diesem Gerät)
  bool get exactAlarmAsked => _prefs.getBool(_exactAsked) ?? false;

  Future<void> setExactAlarmAsked() => _prefs.setBool(_exactAsked, true);

  Future<void> setShoppingTab(bool on) async {
    await _prefs.setBool(_shopping, on);
    notifyListeners();
    _sync({'shopping': on});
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

/// „192.168.178.30:8080“ → „http://192.168.178.30:8080“
String withScheme(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (t.isEmpty || t.contains('://')) return t;
  return 'http://$t';
}
