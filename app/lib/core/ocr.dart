import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/ocr_layout.dart';
import 'api.dart';

/// Eine gelesene Seite: das (gerade gerückte) Foto und seine Textzeilen
class OcrPage {
  const OcrPage(this.image, this.aspect, this.lines);

  final Uint8List image;

  /// Breite durch Höhe
  final double aspect;
  final List<OcrLine> lines;
}

/// Texterkennung auf dem Gerät, ohne Netz: Android mit Tesseract, iPhone und iPad mit Apple Vision.
class Ocr {
  Ocr._();

  static const _channel = MethodChannel('culinarium/ocr');

  static bool get available =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<OcrPage> read(String path) async {
    final Map<String, Object?> r;
    try {
      r = (await _channel.invokeMapMethod<String, Object?>('read', path))!;
    } on PlatformException {
      throw ApiException('ocr_failed');
    }
    final lines = [
      for (final raw in r['lines'] as List)
        if (raw case [final String text, final num l, final num t, final num rt, final num b, final num conf])
          OcrLine(text.trim(), Rect.fromLTRB(l.toDouble(), t.toDouble(), rt.toDouble(), b.toDouble()), conf.toDouble()),
    ];
    return OcrPage(
      r['image'] as Uint8List,
      (r['aspect'] as num).toDouble(),
      // Tesseract erkennt Spalten selbst
      arrangeLines(lines, reorder: defaultTargetPlatform == TargetPlatform.iOS),
    );
  }
}
