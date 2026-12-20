import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Geteilte Links aus anderen Apps (bisher nur Android).
class ShareInbox {
  ShareInbox._();

  static const _channel = MethodChannel('culinarium/share');

  /// Ruft [onLink] für den Link, mit dem die App gestartet wurde, und für jeden später geteilten.
  static Future<void> listen(ValueChanged<String> onLink) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      final link = call.method == 'shared' ? firstLink(call.arguments as String?) : null;
      if (link != null) onLink(link);
    });
    try {
      final link = firstLink(await _channel.invokeMethod<String>('initial'));
      if (link != null) onLink(link);
    } on PlatformException {
      // Kein geteilter Text
    }
  }

  /// Erste Webadresse im Text („Schau dir das an: https://…“)
  static String? firstLink(String? text) => text == null ? null : RegExp(r'https?://[^\s<>"]+').firstMatch(text)?[0];
}
