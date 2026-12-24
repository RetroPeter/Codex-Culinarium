import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'server_url.dart';
import 'api_exception.dart';

export 'api_exception.dart';

/// Zugangsdaten nach Anmeldung oder Erneuerung.
class Tokens {
  const Tokens(this.access, this.refresh);

  final String access;
  final String refresh;

  factory Tokens.fromJson(Map<String, dynamic> j) => Tokens(j['access_token'] as String, j['refresh_token'] as String);
}

/// Der einzige Weg zum Server. Erneuert das Zugriffstoken bei 401 selbst,
/// und zwar nur einmal gleichzeitig, auch wenn viele Anfragen parallel scheitern.
class Api {
  Api(String baseUrl, {this.onTokens, this.onSignedOut})
    : _dio = Dio(
        BaseOptions(
          baseUrl: '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/v1',
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 90),
          // Keine Umleitung von https auf http; die Anmeldung folgt ohnehin keiner
          followRedirects: false,
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          // Im Browser kommt die App vom Server selbst, dort gibt es nichts zu prüfen
          if (!kIsWeb && !serverAllowed(options.baseUrl)) {
            return handler.reject(DioException(requestOptions: options, error: ApiException('https_required')));
          }
          final access = _tokens?.access;
          if (access != null && options.extra['auth'] != false) {
            options.headers['Authorization'] = 'Bearer $access';
          }
          handler.next(options);
        },
        onError: (e, handler) async {
          final retried = e.requestOptions.extra['retried'] == true;
          if (e.response?.statusCode != 401 || retried || _tokens == null || e.requestOptions.extra['auth'] == false) {
            return handler.next(e);
          }
          if (!await _refreshOnce()) return handler.next(e);
          final options = e.requestOptions..extra['retried'] = true;
          try {
            handler.resolve(await _dio.fetch(options));
          } on DioException catch (err) {
            handler.next(err);
          }
        },
      ),
    );
  }

  final Dio _dio;
  final void Function(Tokens?)? onTokens;
  final void Function()? onSignedOut;
  Tokens? _tokens;
  Future<bool>? _refreshing;

  Future<Map<String, dynamic>>? _system;

  /// Meldet sich dort ein Codex Culinarium Server? Andere (auch Cartarium) antworten sehr ähnlich.
  static bool isCulinarium(Object? system) => system is Map && system['name'] == 'Codex Culinarium Server';

  /// Angaben des Servers. Läuft vor der ersten Anfrage, damit Zugangsdaten nie an einen fremden Server gehen.
  Future<Map<String, dynamic>> system() async {
    try {
      return await (_system ??= _loadSystem());
    } catch (_) {
      _system = null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _loadSystem() async {
    try {
      final r = await _dio.get<Object?>('/system', options: Options(extra: {'auth': false}));
      if (isCulinarium(r.data)) return Map<String, dynamic>.from(r.data! as Map);
    } on DioException catch (e) {
      if (!foreignAnswer(e)) throw _toApiException(e);
    }
    throw ApiException('wrong_server');
  }

  String get baseUrl => _dio.options.baseUrl;

  /// Adresse des Servers ohne `/api/v1` (für Fotos unter `/images/…`)
  String get origin => baseUrl.substring(0, baseUrl.length - '/api/v1'.length);
  String? get accessToken => _tokens?.access;
  bool get signedIn => _tokens != null;

  void useTokens(Tokens? tokens) => _tokens = tokens;

  Future<bool> _refreshOnce() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<bool> _refresh() async {
    final refresh = _tokens?.refresh;
    if (refresh == null) return false;
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refresh},
        options: Options(extra: {'auth': false}),
      );
      _setTokens(Tokens.fromJson(r.data!));
      return true;
    } on DioException catch (e) {
      // Nur bei abgelehntem Token abmelden; ohne Netz bleibt die Sitzung
      if (e.response?.statusCode == 401) {
        _setTokens(null);
        onSignedOut?.call();
      }
      return false;
    }
  }

  void _setTokens(Tokens? t) {
    _tokens = t;
    onTokens?.call(t);
  }

  /// Anmeldung und Einrichtung liefern neue Tokens.
  Future<void> signIn(String path, Map<String, dynamic> body) async {
    final data = await request<Map<String, dynamic>>('POST', path, body: body, auth: false);
    _setTokens(Tokens.fromJson(data));
  }

  Future<void> signOut() async {
    final refresh = _tokens?.refresh;
    if (refresh != null) {
      try {
        await request<void>('POST', '/auth/logout', body: {'refresh_token': refresh});
      } on ApiException {
        // Abmelden klappt lokal auch ohne Server
      }
    }
    _setTokens(null);
  }

  Future<T> request<T>(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    bool auth = true,
    ResponseType? type,
  }) async {
    if (!kIsWeb) await system();
    try {
      final r = await _dio.request<T>(
        path,
        data: body,
        queryParameters: query == null
            ? null
            : {
                for (final e in query.entries)
                  if (e.value != null && e.value != '') e.key: e.value,
              },
        options: Options(method: method, extra: {'auth': auth}, responseType: type),
      );
      return r.data as T;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<T> get<T>(String path, [Map<String, Object?>? query]) => request<T>('GET', path, query: query);
  Future<T> post<T>(String path, [Object? body]) => request<T>('POST', path, body: body);
  Future<T> put<T>(String path, [Object? body]) => request<T>('PUT', path, body: body);
  Future<T> patch<T>(String path, [Object? body]) => request<T>('PATCH', path, body: body);
  Future<T> delete<T>(String path) => request<T>('DELETE', path);

  /// Rohe Daten hochladen (Foto, Datei-Import)
  Future<T> upload<T>(
    String path,
    List<int> data, {
    String contentType = 'application/octet-stream',
    String method = 'POST',
  }) async {
    if (!kIsWeb) await system();
    try {
      final r = await _dio.request<T>(
        path,
        data: Stream.fromIterable([data]),
        options: Options(
          method: method,
          headers: {Headers.contentTypeHeader: contentType, Headers.contentLengthHeader: data.length},
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return r.data as T;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  /// Rohdaten, z. B. die Sicherung aller Rezepte
  Future<List<int>> bytes(String path, [Map<String, Object?>? query]) =>
      request<List<int>>('GET', path, query: query, type: ResponseType.bytes);

  static ApiException _toApiException(DioException e) {
    if (e.error case final ApiException own) return own;
    final data = e.response?.data;
    if (data is Map && data['code'] is String) {
      return ApiException(data['code'] as String, e.response?.statusCode, Map<String, dynamic>.from(data));
    }
    if (untrustedCertificate(e)) return ApiException('certificate_untrusted');
    if (e.response == null) return ApiException('network');
    return ApiException('http_${e.response!.statusCode}', e.response!.statusCode);
  }
}
