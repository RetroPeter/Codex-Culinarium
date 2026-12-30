import 'dart:io';

import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/core/share.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/recipe_parser.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gleicher Link wie ein vorhandenes Rezept: im Link-Feld nachfragen, in der Warteliste überspringen.
void main() {
  const saved = 'https://www.chefkoch.de/rezepte/1/kuchen.html';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<Kitchen> kitchen() async {
    final k = await Kitchen.withFiles(
      await LocalFiles.at(Directory('${Directory.systemTemp.path}/rz-dup-${DateTime.now().microsecondsSinceEpoch}')),
    );
    await k.save(null, RecipeDraft(name: 'Kuchen', sourceUrl: saved));
    return k;
  }

  test('gleiche Adresse trotz anderer Schreibweise', () async {
    for (final same in [
      saved,
      'http://chefkoch.de/rezepte/1/kuchen.html',
      'https://WWW.Chefkoch.de/rezepte/1/kuchen.html/',
      'https://www.chefkoch.de/rezepte/1/kuchen.html?utm_source=app&fbclid=x#zutaten',
      'https://www.chefkoch.de:443/rezepte/1/kuchen.html',
    ]) {
      expect(sourceKey(same), sourceKey(saved), reason: same);
    }
    for (final other in [
      'https://www.chefkoch.de/rezepte/2/kuchen.html',
      'https://www.chefkoch.de/rezepte/1/kuchen.html?portionen=8',
      'https://chefkoch.com/rezepte/1/kuchen.html',
      'https://www.chefkoch.de:8443/rezepte/1/kuchen.html',
    ]) {
      expect(sourceKey(other), isNot(sourceKey(saved)), reason: other);
    }
    expect(sourceKey(null), isNull);
    expect(sourceKey('kein Link'), isNull);
    expect(sourceKey('mailto:a@b.de'), isNull);

    final k = await kitchen();
    expect(recipeFromSource(k.recipes, 'http://chefkoch.de/rezepte/1/kuchen.html')?.name, 'Kuchen');
    expect(recipeFromSource(k.recipes, 'https://www.chefkoch.de/rezepte/2/x.html'), isNull);
    expect(recipeFromSource(k.recipes, null), isNull);
  });

  test('Warteliste: vorhandenes Rezept wird übersprungen und gemeldet', () async {
    final web = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    web.listen((req) {
      req.response.headers.contentType = ContentType.html;
      req.response.write(
        '<html><script type="application/ld+json">{"@type":"Recipe","name":"Neu",'
        '"recipeIngredient":["1 Ei"],"recipeInstructions":["Kochen"]}</script></html>',
      );
      req.response.close();
    });
    addTearDown(() => web.close(force: true));
    final k = await kitchen();
    final fresh = 'http://127.0.0.1:${web.port}/neu';

    final r = (await ShareQueue.run(k, ['$saved?utm_medium=share', fresh, '$fresh/']))!;
    expect(r.imported, 1);
    expect(r.existing, ['Kuchen', 'Neu']);
    expect(r.failed, isEmpty);
    expect(r.waiting, 0);
    expect(k.recipes.map((e) => e.name), ['Kuchen', 'Neu']);
  });
}
