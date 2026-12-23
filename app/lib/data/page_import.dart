import 'package:dio/dio.dart';

import '../core/api_exception.dart';
import '../core/models.dart';
import 'recipe_parser.dart';

/// Liest ein Rezept aus einer Webseite. Liefert den Entwurf, ob er vollständig ist, das Foto und den
/// Grund, falls ein vorhandenes Foto nicht geladen werden konnte.
Future<(RecipeDraft, bool, List<int>?, String?)> fetchRecipePage(String url) async {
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
      return (parsed.draft, parsed.complete, bytes, null);
    }
    failure ??= reason;
  }
  return (parsed.draft, parsed.complete, null, failure);
}

const _browserAgent =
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
