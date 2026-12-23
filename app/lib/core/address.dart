/// Adressen von Server und GoodsList: http nur im lokalen Netz, sonst https.
/// Dieselbe Regel steht im Server (`netguard::http_allowed`).
library;

import 'dart:async';

import 'package:dio/dio.dart';

import 'api_exception.dart';

/// Endungen, die es nur im eigenen Netz gibt (gleiche Liste wie bei GoodsList und Cartarium)
const _localSuffixes = ['.local', '.lan', '.home.arpa', '.internal'];

/// So lange darf eine Adresse beim Ausprobieren schweigen
const _probeTime = Duration(seconds: 4);

/// „192.168.178.30:8080“ → „http://192.168.178.30:8080“, „kochen.example.de“ → „https://kochen.example.de“.
/// Eine angegebene Art bleibt stehen; Schrägstriche am Ende fallen weg.
String withScheme(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (t.isEmpty || t.contains('://')) return t;
  return httpAllowed('http://$t') ? 'http://$t' : 'https://$t';
}

/// Adressen zum Ausprobieren: ohne Angabe erst https, dann http (nur lokal); sonst wie eingegeben.
List<String> serverCandidates(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (t.isEmpty) return [];
  if (t.contains('://')) return [t];
  return ['https://$t', if (httpAllowed('http://$t')) 'http://$t'];
}

/// Die erste Adresse, unter der [path] passend antwortet ([accept]); eine einzige wird ohne Probe genommen.
/// Antwortet nur etwas anderes, kommt diese Adresse zurück, und der Aufrufer meldet den falschen Server.
/// Ein ungültiges Zertifikat ist nie ein Grund, auf http auszuweichen.
Future<String> findServer(String raw, String path, {bool Function(Object? data)? accept}) async {
  final candidates = serverCandidates(raw);
  if (candidates.isEmpty || (Uri.tryParse(candidates.first)?.host.isEmpty ?? true)) throw ApiException('invalid_url');
  if (candidates.length == 1) return candidates.single;
  String? other;
  for (final url in candidates) {
    final dio = Dio(BaseOptions(connectTimeout: _probeTime, receiveTimeout: _probeTime, followRedirects: false));
    try {
      final r = await dio.get<Object?>('$url$path').timeout(_probeTime);
      if (accept == null || accept(r.data)) return url;
      other ??= url;
    } on DioException catch (e) {
      if (untrustedCertificate(e)) throw ApiException('certificate_untrusted');
      if (e.response != null || e.error is FormatException) other ??= url;
    } on TimeoutException {
      // Keine Antwort: nächste Adresse
    } finally {
      dio.close(force: true);
    }
  }
  return other ?? (throw ApiException('network'));
}

/// Meldet sich dort GoodsList? Seit 1.5.6 nennt der Server seinen Namen, ältere erkennt man an `words_hash`.
/// Dieselbe Regel steht im Server (`shopping::is_goodslist`).
bool isGoodsList(Object? info) =>
    info is Map &&
    (info.containsKey('name')
        ? info['name'] == 'GoodsList'
        : info['version'] is String && info['words_hash'] is String);

/// Läuft vor jeder Anfrage mit Listencode, damit der nie an einen fremden Server geht.
Future<void> requireGoodsList(String url) async {
  if (!httpAllowed(url)) throw ApiException('https_required');
  final dio = Dio(BaseOptions(connectTimeout: _probeTime, receiveTimeout: _probeTime, followRedirects: false));
  try {
    final r = await dio.get<Object?>('$url/info').timeout(_probeTime);
    if (!isGoodsList(r.data)) throw ApiException('wrong_goodslist');
  } on DioException catch (e) {
    if (untrustedCertificate(e)) throw ApiException('certificate_untrusted');
    throw ApiException(foreignAnswer(e) ? 'wrong_goodslist' : 'goodslist_unreachable');
  } on TimeoutException {
    throw ApiException('goodslist_unreachable');
  } finally {
    dio.close(force: true);
  }
}

/// Kam die Antwort von etwas anderem als dem gesuchten Server? 403, 429 und 5xx schickt auch der eigene
/// (nur Heimnetz, zu viele Versuche) oder sein Proxy.
bool foreignAnswer(DioException e) {
  final status = e.response?.statusCode;
  return status == null ? e.error is FormatException : status < 500 && status != 403 && status != 429;
}

/// Selbst ausgestellt, abgelaufen oder für einen anderen Namen
bool untrustedCertificate(DioException e) =>
    e.type == DioExceptionType.badCertificate || '${e.error}'.contains('CERTIFICATE_VERIFY_FAILED');

/// https immer, http nur zu Adressen im lokalen Netz
bool httpAllowed(String url) {
  final u = Uri.tryParse(url);
  if (u == null || u.host.isEmpty) return false;
  return u.scheme == 'https' || (u.scheme == 'http' && isLocalHost(u.host));
}

/// Heimnetz, VPN-Bereiche, eigener Rechner und lokale Namen. Fragt nie das DNS.
bool isLocalHost(String raw) {
  final host = raw.toLowerCase().replaceAll(RegExp(r'\.$'), '');
  if (host.contains(':')) {
    if (host == '::1') return true;
    final first = int.tryParse(host.split(':').first, radix: 16) ?? 0;
    return (first & 0xfe00) == 0xfc00 || (first & 0xffc0) == 0xfe80;
  }
  final parts = host.split('.');
  // Beginnt der letzte Teil mit einer Ziffer, ist es eine IP-Adresse (auch in Kurzform wie 134744072)
  if (parts.last.startsWith(RegExp('[0-9]'))) {
    final n = [for (final p in parts) RegExp(r'^(0|[1-9]\d{0,2})$').hasMatch(p) ? int.parse(p) : 256];
    if (n.length != 4 || n.any((v) => v > 255)) return false;
    return n[0] == 10 ||
        n[0] == 127 ||
        (n[0] == 172 && n[1] >= 16 && n[1] <= 31) ||
        (n[0] == 192 && n[1] == 168) ||
        (n[0] == 169 && n[1] == 254) ||
        (n[0] == 100 && n[1] >= 64 && n[1] <= 127);
  }
  return host.isNotEmpty && (parts.length == 1 || _localSuffixes.any((s) => '.$host'.endsWith(s)));
}
