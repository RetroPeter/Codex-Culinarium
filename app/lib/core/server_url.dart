/// Adressen von Server und GoodsList: http nur im lokalen Netz, sonst https.
/// Dieselbe Regel steht im Server (`netguard::http_allowed`).
library;

import 'dart:async';

import 'package:dio/dio.dart';

import 'api_exception.dart';

/// So lange darf eine Adresse beim Ausprobieren schweigen
const probeTime = Duration(seconds: 4);

/// „192.168.178.30:8080“ → „http://192.168.178.30:8080“, „kochen.example.de“ → „https://kochen.example.de“.
/// Eine angegebene Art bleibt stehen; Schrägstriche am Ende fallen weg.
String withScheme(String raw) {
  final t = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (t.isEmpty || t.contains('://')) return t;
  return serverAllowed('http://$t') ? 'http://$t' : 'https://$t';
}

/// Adressen zum Ausprobieren: ohne Angabe erst https, dann http; mit Angabe nur die eingegebene.
/// Übrig bleibt nur, was [serverAllowed] zulässt, notfalls nichts.
List<String> serverCandidates(String input) {
  final text = input.trim().replaceAll(RegExp(r'/+$'), '');
  if (text.isEmpty) return [];
  final urls = text.contains('://') ? [text] : ['https://$text', 'http://$text'];
  return urls.where(serverAllowed).toList();
}

/// Die erste Adresse, unter der [path] passend antwortet ([accept]); eine einzige wird ohne Probe genommen.
/// Antwortet nur etwas anderes, kommt diese Adresse zurück, und der Aufrufer meldet den falschen Server.
/// Ein ungültiges Zertifikat ist nie ein Grund, auf http auszuweichen.
Future<String> findServer(String raw, String path, {bool Function(Object? data)? accept}) async {
  final candidates = serverCandidates(raw);
  if (candidates.isEmpty) {
    // Mit Angabe und Rechnernamen fehlt nur die Verschlüsselung
    final typed = Uri.tryParse(raw.trim())?.host.isNotEmpty ?? false;
    throw ApiException(typed ? 'https_required' : 'invalid_url');
  }
  if (candidates.length == 1) return candidates.single;
  String? other;
  for (final url in candidates) {
    final dio = Dio(BaseOptions(connectTimeout: probeTime, receiveTimeout: probeTime, followRedirects: false));
    try {
      final r = await dio.get<Object?>('$url$path').timeout(probeTime);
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

/// Kam die Antwort von etwas anderem als dem gesuchten Server? 403, 429 und 5xx schickt auch der eigene
/// (nur Heimnetz, zu viele Versuche) oder sein Proxy.
bool foreignAnswer(DioException e) {
  final status = e.response?.statusCode;
  return status == null ? e.error is FormatException : status < 500 && status != 403 && status != 429;
}

/// Selbst ausgestellt, abgelaufen oder für einen anderen Namen
bool untrustedCertificate(DioException e) =>
    e.type == DioExceptionType.badCertificate || '${e.error}'.contains('CERTIFICATE_VERIFY_FAILED');

/// https immer, http nur zu Adressen im lokalen Netz. Dieselbe Regel gilt in allen Apps;
/// ihre Fälle stehen in `testdata/server-addresses.json`.
bool serverAllowed(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'https' || (uri.scheme == 'http' && isLocalHost(uri.host));
}

/// Lokales Netz: private und Link-Local-Adressen, der Bereich von VPN-Diensten (100.64.0.0/10),
/// Namen ohne Punkt und die üblichen Endungen im Heimnetz. Geprüft wird nur die Schreibweise;
/// wohin ein Name auflöst, weiß die App nicht.
bool isLocalHost(String rawHost) {
  var host = rawHost.trim().toLowerCase();
  if (host.startsWith('[') && host.endsWith(']')) host = host.substring(1, host.length - 1);
  host = host.replaceAll(RegExp(r'\.+$'), '');
  if (host.isEmpty) return false;
  if (host.contains(':')) {
    if (host == '::1') return true;
    // fc00::/7 (privat) und fe80::/10 (Link-Local)
    final first = int.tryParse(host.split(':').first, radix: 16);
    return first != null && (first & 0xfe00 == 0xfc00 || first & 0xffc0 == 0xfe80);
  }
  final parts = host.split('.');
  if (parts.last.startsWith(RegExp('[0-9]'))) {
    // Eine IPv4-Adresse hat vier Dezimalzahlen ohne führende Null. Alles andere, das auf eine
    // Zahl endet (134744072, 0x08080808, 192.168.1), ist eine Adresse in anderer Schreibweise.
    final n = [for (final p in parts) RegExp(r'^(0|[1-9]\d{0,2})$').hasMatch(p) ? int.parse(p) : 256];
    if (n.length != 4 || n.any((v) => v > 255)) return false;
    return n[0] == 10 ||
        n[0] == 127 ||
        (n[0] == 172 && n[1] >= 16 && n[1] <= 31) ||
        (n[0] == 192 && n[1] == 168) ||
        (n[0] == 169 && n[1] == 254) ||
        (n[0] == 100 && n[1] >= 64 && n[1] <= 127);
  }
  // Ein Name ohne Punkt beginnt mit einem Buchstaben
  if (parts.length == 1) return host.startsWith(RegExp('[a-z]'));
  return const ['.local', '.lan', '.home.arpa', '.internal'].any(host.endsWith);
}
