import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';
import 'repository.dart';

/// Verbindung zum Server und angemeldeter Benutzer. Die Oberfläche hört auf Änderungen.
class Session extends ChangeNotifier {
  Session._(this._prefs, this._secure);

  static const _serverKey = 'server_url';
  static const _refreshKey = 'refresh_token';
  static const _accessKey = 'access_token';
  static const _lastUserKey = 'last_user';
  static const _localKey = 'local_mode';

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  Api? _api;
  SystemInfo? _system;
  User? _user;

  /// Server war beim Start nicht erreichbar; die App arbeitet mit der gespeicherten Anmeldung weiter
  bool unreachable = false;

  /// Ohne Server nutzen (App): alles bleibt auf dem Gerät
  bool get localMode => !kIsWeb && (_prefs.getBool(_localKey) ?? false);

  Api get api => _api!;
  Repository get repo => Repository(api);
  SystemInfo? get system => _system;
  User? get user => _user;
  String? get serverUrl => _prefs.getString(_serverKey);
  bool get hasServer => _api != null;
  bool get signedIn => _user != null;

  /// Kennung von Server und Konto für den Abgleich
  String? get syncKey => _user == null ? null : '${api.origin}|${_user!.id}';

  /// Im Browser kommt die App vom Server selbst, die Adresse steht also fest.
  static bool get fixedServer => kIsWeb;

  static Future<Session> load() async {
    final s = Session._(await SharedPreferences.getInstance(), const FlutterSecureStorage());
    await s._restore();
    return s;
  }

  Future<void> _restore() async {
    final url = fixedServer ? Uri.base.origin : serverUrl;
    if (url == null) return;
    _connectTo(url);
    final refresh = await _secure.read(key: _refreshKey);
    if (refresh == null) return;
    _api!.useTokens(Tokens(await _secure.read(key: _accessKey) ?? '', refresh));
    try {
      await refreshAccount();
    } on ApiException catch (e) {
      // Ohne Netz oder bei Serverfehler: mit der gespeicherten Anmeldung weiterarbeiten
      if (e.code == 'network' || (e.status ?? 0) >= 500) {
        final raw = _prefs.getString(_lastUserKey);
        if (raw != null) _user = User.fromJson(jsonDecode(raw) as Json);
        unreachable = true;
      } else {
        await _forget();
      }
    }
  }

  /// „Ohne Server nutzen“ ein- oder ausschalten
  Future<void> setLocalMode(bool on) async {
    await _prefs.setBool(_localKey, on);
    notifyListeners();
  }

  /// Nach „Server nicht erreichbar“ erneut versuchen
  Future<void> retry() async {
    await refreshAccount();
    unreachable = false;
    notifyListeners();
  }

  void _connectTo(String url) {
    _api = Api(
      url,
      onTokens: _storeTokens,
      onSignedOut: () {
        unawaited(_forget().whenComplete(notifyListeners));
      },
    );
  }

  Future<void> _storeTokens(Tokens? t) async {
    if (t == null) return _forget();
    await _secure.write(key: _refreshKey, value: t.refresh);
    await _secure.write(key: _accessKey, value: t.access);
  }

  Future<void> _forget() async {
    _user = null;
    await _prefs.remove(_lastUserKey);
    await _secure.delete(key: _refreshKey);
    await _secure.delete(key: _accessKey);
  }

  /// Prüft eine Server-Adresse und merkt sie sich.
  Future<SystemInfo> connect(String url) async {
    final normalized = normalizeServerUrl(url);
    _connectTo(normalized);
    _system = SystemInfo.fromJson(await api.request<Json>('GET', '/system', auth: false));
    if (!fixedServer) await _prefs.setString(_serverKey, normalized);
    notifyListeners();
    return _system!;
  }

  Future<void> login(String username, String password) async {
    await api.signIn('/auth/login', {'username': username, 'password': password, 'device': _device});
    await refreshAccount();
  }

  Future<void> setup(String username, String password, String displayName) async {
    await api.signIn('/system/setup', {
      'username': username,
      'password': password,
      'display_name': displayName,
      'device': _device,
    });
    await refreshAccount();
  }

  Future<void> refreshAccount() async {
    _system ??= SystemInfo.fromJson(await api.request<Json>('GET', '/system', auth: false));
    final user = User.fromJson(await api.get<Json>('/me'));
    _user = user;
    await _prefs.setString(_lastUserKey, jsonEncode(user.toJson()));
    await _prefs.setBool(_localKey, false);
    unreachable = false;
    notifyListeners();
  }

  /// Abmelden. In der App bleiben die Rezepte auf dem Gerät und die App läuft ohne Server weiter.
  Future<void> logout() async {
    await api.signOut();
    await _forget();
    unreachable = false;
    if (!kIsWeb) await _prefs.setBool(_localKey, true);
    notifyListeners();
  }

  /// Auf der Anmeldeseite: andere Adresse eingeben (ohne den „ohne Server“-Zustand zu ändern)
  Future<void> forgetServer() async {
    await _prefs.remove(_serverKey);
    _api = null;
    _system = null;
    notifyListeners();
  }

  /// Nur in der App: zurück zur Eingabe der Server-Adresse.
  Future<void> changeServer() async {
    if (signedIn) await logout();
    await _forget();
    await _prefs.remove(_serverKey);
    _api = null;
    _system = null;
    unreachable = false;
    await _prefs.setBool(_localKey, true);
    notifyListeners();
  }

  static String get _device => kIsWeb ? 'Browser' : defaultTargetPlatform.name;
}

/// `192.168.1.5:4040` → `http://192.168.1.5:4040`; Schrägstriche am Ende fallen weg.
String normalizeServerUrl(String input) {
  var url = input.trim().replaceAll(RegExp(r'/+$'), '');
  if (!url.contains('://')) url = 'http://$url';
  return url;
}
