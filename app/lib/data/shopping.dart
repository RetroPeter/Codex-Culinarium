// Einkaufen: Zutaten zusammenzählen und an eine GoodsList-Liste schicken.

import 'dart:async';

import 'package:dio/dio.dart';

import '../core/server_url.dart';
import '../core/api_exception.dart';
import '../core/format.dart';
import '../core/models.dart';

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

/// Zutaten mehrerer Rezepte, je mit ihrem Faktor umgerechnet. Gleiche Zutat mit gleicher Einheit wird
/// zusammengezählt; nennt ein Rezept sie ohne Menge („Salz“), bleibt die Summe offen.
List<(String food, String unit, double? amount, List<String> recipes)> sumIngredients(
  Iterable<(Recipe, double factor)> recipes,
) {
  final rows = <(String, String), (String, String, double?, List<String>)>{};
  for (final (r, factor) in recipes) {
    for (final i in r.ingredients) {
      final key = (i.food.toLowerCase(), i.unit);
      final a = i.amount == null ? null : i.amount! * factor;
      final old = rows[key];
      if (old == null) {
        rows[key] = (i.food, i.unit, a, [r.name]);
        continue;
      }
      final sum = old.$3 == null || a == null ? null : old.$3! + a;
      rows[key] = (old.$1, i.unit, sum, old.$4.contains(r.name) ? old.$4 : [...old.$4, r.name]);
    }
  }
  return rows.values.toList();
}

/// Kurzform für die Anzeige von Mengen in der Einkaufsliste
String shopAmount(double? amount, String unit, String decimal) =>
    amount == null ? unit : '${formatAmount(amount, unit, decimal: decimal)} $unit'.trim();

/// Meldet sich dort GoodsList? Seit 1.5.6 nennt der Server seinen Namen, ältere erkennt man an `words_hash`.
/// Dieselbe Regel steht im Server (`shopping::is_goodslist`).
bool isGoodsList(Object? info) =>
    info is Map &&
    (info.containsKey('name')
        ? info['name'] == 'GoodsList'
        : info['version'] is String && info['words_hash'] is String);

/// Läuft vor jeder Anfrage mit Listencode, damit der nie an einen fremden Server geht.
Future<void> requireGoodsList(String url) async {
  if (!serverAllowed(url)) throw ApiException('https_required');
  final dio = Dio(BaseOptions(connectTimeout: probeTime, receiveTimeout: probeTime, followRedirects: false));
  try {
    final r = await dio.get<Object?>('$url/info').timeout(probeTime);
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

/// Schickt Zutaten an die Liste. Liefert (hinzugefügt, schon auf der Liste).
Future<(int, int)> postGoods(GoodsTarget t, List<(String, String)> items) async {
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

String _cut(String s, int max) => s.length <= max ? s : s.substring(0, max);
