import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:codex_culinarium/core/share.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Warteliste aus dem Teilen-Fenster: still übernehmen, Fehler melden, ohne Netz liegen lassen.
void main() {
  late HttpServer web;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    web = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    web.listen((req) {
      final name = req.uri.path.substring(1);
      req.response.headers.contentType = ContentType.html;
      req.response.write(
        name.startsWith('rezept')
            ? '<html><script type="application/ld+json">{"@type":"Recipe","name":"$name",'
                  '"recipeIngredient":["1 Ei"],"recipeInstructions":["Kochen"]}</script></html>'
            : '<html><title>Kein Rezept</title></html>',
      );
      req.response.close();
    });
  });

  tearDown(() => web.close(force: true));

  Future<Kitchen> kitchen() async => Kitchen.withFiles(
    await LocalFiles.at(Directory('${Directory.systemTemp.path}/rz-share-${DateTime.now().microsecondsSinceEpoch}')),
  );

  test('viele Links nacheinander, Fehler gemeldet, ohne Netz bleibt der Link liegen', () async {
    final k = await kitchen();
    final base = 'http://127.0.0.1:${web.port}';
    final links = [for (var i = 1; i <= 25; i++) '$base/rezept$i', '$base/blog', 'http://127.0.0.1:1/weg'];
    int? started;
    final r = (await ShareQueue.run(k, [...links, '$base/rezept1'], onStart: (n) => started = n))!;

    expect(started, 27, reason: 'doppelte Links nur einmal');
    expect(r.imported, 25);
    expect(k.recipes.map((e) => e.name).toSet(), {for (var i = 1; i <= 25; i++) 'rezept$i'});
    expect(r.failed.map((f) => f.$1), ['$base/blog', 'http://127.0.0.1:1/weg']);
    expect(r.waiting, 1);
    expect((await SharedPreferences.getInstance()).getStringList('share_queue'), ['http://127.0.0.1:1/weg']);

    // Nächster Durchlauf: der liegengebliebene Link bekommt einen neuen Versuch
    final again = (await ShareQueue.run(k, const []))!;
    expect(again.imported, 0);
    expect(again.waiting, 1);
  });

  test('Link aus geteiltem Text', () {
    expect(
      ShareInbox.firstLink('Schau mal: https://www.chefkoch.de/rezepte/1/x.html toll'),
      'https://www.chefkoch.de/rezepte/1/x.html',
    );
    expect(ShareInbox.firstLink('kein Link'), isNull);
  });
}
