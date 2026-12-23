import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/kitchen.dart';
import '../data/recipe_text.dart';
import 'api.dart';

/// Geteilte Links und Rezepttexte aus anderen Apps.
/// Android: direkt per Intent, eins nach dem anderen.
/// iOS: das Teilen-Fenster legt alles in eine Warteliste, die App holt sie
/// beim Start und bei jedem Zurückwechseln vollständig ab.
class ShareInbox {
  ShareInbox._();

  static const _channel = MethodChannel('culinarium/share');
  static AppLifecycleListener? _lifecycle;

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// Meldet alles, was seit dem letzten Abholen geteilt wurde: Links zusammen, ganze Rezepttexte einzeln.
  static Future<void> listen({required ValueChanged<List<String>> onLinks, required ValueChanged<String> onText}) async {
    if (kIsWeb) return;
    if (!_ios && defaultTargetPlatform != TargetPlatform.android) return;

    Future<void> pickUp() async {
      try {
        final texts = _ios
            ? await _channel.invokeListMethod<String>('pending') ?? const []
            : [?await _channel.invokeMethod<String>('initial')];
        final (links, recipes) = sort(texts);
        // iOS meldet sich immer, damit liegengebliebene Links einen neuen Versuch bekommen
        if (_ios || links.isNotEmpty) onLinks(links);
        recipes.forEach(onText);
      } on PlatformException {
        // Nichts geteilt
      } on MissingPluginException {
        // Ältere Fassung ohne Teilen
      }
    }

    if (_ios) {
      _lifecycle?.dispose();
      _lifecycle = AppLifecycleListener(onResume: pickUp);
    } else {
      _channel.setMethodCallHandler((call) async {
        if (call.method != 'shared') return;
        final (links, recipes) = sort([?call.arguments as String?]);
        if (links.isNotEmpty) onLinks(links);
        recipes.forEach(onText);
      });
    }
    await pickUp();
  }

  /// Trennt Links („Schau mal: https://…“) von ganzen Rezepttexten, auch wenn darin ein Link vorkommt.
  static (List<String> links, List<String> recipes) sort(List<String> texts) {
    final links = <String>[];
    final recipes = <String>[];
    for (final t in texts) {
      final link = firstLink(t);
      if (link != null && !looksLikeRecipe(t)) {
        links.add(link);
      } else if (t.trim().isNotEmpty) {
        recipes.add(t);
      }
    }
    return (links, recipes);
  }

  /// Erste Webadresse im Text („Schau dir das an: https://…“)
  static String? firstLink(String? text) => text == null ? null : RegExp(r'https?://[^\s<>"]+').firstMatch(text)?[0];
}

/// Ergebnis eines Durchlaufs der Warteliste
typedef ShareResult = ({int imported, List<(String, Object)> failed, int waiting});

/// Warteliste aus dem Teilen-Fenster: wird nacheinander ohne Rückfrage importiert.
/// Ohne Begrenzung; die Links bleiben gespeichert, bis sie übernommen sind.
/// Ist die Seite gerade nicht erreichbar (kein Netz), bleibt der Link für später liegen.
class ShareQueue {
  ShareQueue._();

  static const _key = 'share_queue';
  static bool _running = false;

  /// Hängt [links] an die gespeicherte Warteliste und arbeitet sie ab.
  /// [onStart] meldet die Anzahl, bevor es losgeht. Läuft schon ein Durchlauf, kommen die
  /// Links nur in die Liste und werden dort mit erledigt.
  static Future<ShareResult?> run(Kitchen kitchen, List<String> links, {ValueChanged<int>? onStart}) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_key) ?? [];
    for (final link in links) {
      if (!queue.contains(link)) queue.add(link);
    }
    await prefs.setStringList(_key, queue);
    if (_running || queue.isEmpty) return null;

    _running = true;
    onStart?.call(queue.length);
    var imported = 0;
    final failed = <(String, Object)>[];
    try {
      while (true) {
        final pending = prefs.getStringList(_key) ?? [];
        final next = pending.where((l) => !failed.any((f) => f.$1 == l)).firstOrNull;
        if (next == null) break;
        try {
          final (draft, _, _) = await kitchen.importUrl(next);
          // Ohne Zutaten und Schritte ist es kein Rezept (Blogartikel, Startseite …)
          if (draft.ingredients.isEmpty && draft.steps.isEmpty) throw ApiException('no_recipe_found');
          await kitchen.save(null, draft);
          imported++;
        } on ApiException catch (e) {
          failed.add((next, e));
          // Ohne Netz: liegen lassen und später erneut versuchen
          if (e.code == 'unreachable') continue;
        } catch (e) {
          failed.add((next, e));
        }
        await prefs.setStringList(_key, (prefs.getStringList(_key) ?? [])..remove(next));
      }
    } finally {
      _running = false;
    }
    final waiting = (prefs.getStringList(_key) ?? []).length;
    return (imported: imported, failed: failed, waiting: waiting);
  }
}
