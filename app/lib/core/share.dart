import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Geteilte Links aus anderen Apps.
/// Android: direkt per Intent. iOS: die Teilen-Erweiterung merkt sich den Link,
/// die App holt ihn beim Start und bei jedem Zurückwechseln ab.
class ShareInbox {
  ShareInbox._();

  static const _channel = MethodChannel('culinarium/share');
  static AppLifecycleListener? _lifecycle;

  /// Ruft [onLink] für den Link, mit dem die App gestartet wurde, und für jeden später geteilten.
  static Future<void> listen(ValueChanged<String> onLink) async {
    if (kIsWeb) return;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    if (!ios && defaultTargetPlatform != TargetPlatform.android) return;

    Future<void> pickUp() async {
      try {
        final link = firstLink(await _channel.invokeMethod<String>('initial'));
        if (link != null) onLink(link);
      } on PlatformException {
        // Kein geteilter Text
      } on MissingPluginException {
        // Ältere Fassung ohne Teilen
      }
    }

    if (ios) {
      _lifecycle?.dispose();
      _lifecycle = AppLifecycleListener(onResume: pickUp);
    } else {
      _channel.setMethodCallHandler((call) async {
        final link = call.method == 'shared' ? firstLink(call.arguments as String?) : null;
        if (link != null) onLink(link);
      });
    }
    await pickUp();
  }

  /// Erste Webadresse im Text („Schau dir das an: https://…“)
  static String? firstLink(String? text) => text == null ? null : RegExp(r'https?://[^\s<>"]+').firstMatch(text)?[0];
}
