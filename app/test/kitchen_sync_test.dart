import 'dart:io';

import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

/// Abgleich gegen einen nachgebauten Server: Fälle, die ein echter nur mit Neustart oder
/// absichtlichen Fehlern zeigt.
void main() {
  Future<(Kitchen, Directory)> device() async {
    final dir = await Directory.systemTemp.createTemp('rz-sync');
    addTearDown(() => dir.delete(recursive: true));
    return (await Kitchen.withFiles(await LocalFiles.at(dir)), dir);
  }

  Json onServer(String uid, String name) => {'uid': uid, 'version': 1, 'name': name};

  Iterable<String> pushes(FakeServer server) => server.paths.where((p) => p.startsWith('POST /sync'));

  test('Sicherung zurückgespielt: der Stand des Servers gilt ganz', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(
      seq: 9,
      recipes: [onServer('bleibt-0001', 'Bleibt'), onServer('danach-0001', 'Nach der Sicherung')],
      plan: [
        {'uid': 'plan-0001', 'day': '2026-12-21', 'meal': 'dinner', 'recipe_uid': 'danach-0001'},
      ],
    );
    final (k, dir) = await device();
    // Vor der ersten Verbindung angelegt: gehört dem Gerät und geht mit hoch
    await k.save(null, RecipeDraft(name: 'Vom Gerät'));
    k.connect(server.api, key: 'server|1');
    await k.sync();
    expect(k.recipes.map((r) => r.name), ['Bleibt', 'Nach der Sicherung', 'Vom Gerät']);
    expect(pushes(server), contains('POST /sync/recipe'));

    // Ohne neue Kennung bleibt alles, auch wenn der Server weniger liefert
    server.changes = FakeServer.sync(seq: 10);
    await k.sync();
    expect(k.recipes, hasLength(3));

    // Noch nicht hochgeladen: geändert, markiert, geplant, neu angelegt
    await k.save('bleibt-0001', RecipeDraft(name: 'Bleibt, hier geändert'));
    k.mark('bleibt-0001', favorite: true);
    k.addToPlan(day: '2026-12-22', meal: Meal.lunch, note: 'nur hier');
    await k.save(null, RecipeDraft(name: 'Nur hier'));

    server
      ..epoch = 'zwei'
      ..changes = FakeServer.sync(seq: 4, recipes: [onServer('bleibt-0001', 'Bleibt')])
      ..requests.clear();
    await k.sync();
    expect(k.lastError, isNull);
    expect(pushes(server), isEmpty, reason: 'ein Gerät mit altem Stand schickt nichts mehr');
    expect(k.recipes.map((r) => r.name), ['Bleibt']);
    expect(k.recipe('bleibt-0001')!.favorite, isFalse);
    expect(k.plan('2026-12-01', '2026-12-31'), isEmpty);
    expect(k.conflicts, isEmpty);

    // Danach geht es normal weiter, auch nach einem Neustart der App
    await k.save(null, RecipeDraft(name: 'Neu danach'));
    await k.sync();
    expect(pushes(server), ['POST /sync/recipe']);
    await k.flush();
    final again = await Kitchen.withFiles(await LocalFiles.at(dir));
    again.connect(server.api, key: 'server|1');
    await again.sync();
    expect(again.recipes.map((r) => r.name), ['Bleibt', 'Neu danach']);
  });

  test('Neue Datenbank unter derselben Adresse: hier bleibt alles und geht wieder hoch', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(recipes: [onServer('suppe-0001', 'Suppe'), onServer('salat-0001', 'Salat')]);
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    k.addToPlan(day: '2026-12-21', meal: Meal.dinner, recipeId: 'suppe-0001');
    await k.sync();

    // Server neu aufgesetzt, die alten Daten sind dort verloren: Die Geräte haben die letzte Fassung
    server
      ..id = 'datenbank-2'
      ..epoch = 'frisch'
      ..changes = FakeServer.sync()
      ..requests.clear();
    await k.sync();
    expect(k.lastError, isNull);
    expect(k.recipes.map((r) => r.name), ['Salat', 'Suppe']);
    expect(server.sent('POST /sync/recipe').map((b) => (b! as Map)['uid']), {'suppe-0001', 'salat-0001'});
    expect(server.sent('POST /sync/plan'), hasLength(1));
    expect(k.plan('2026-12-21', '2026-12-21'), hasLength(1));
  });

  test('Server ohne Kennung (ältere Version): nichts wird verworfen', () async {
    final server = await FakeServer.start();
    server
      ..epoch = null
      ..changes = FakeServer.sync(recipes: [onServer('eins-00001', 'Eins')]);
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    await k.save(null, RecipeDraft(name: 'Zwei'));
    server.changes = FakeServer.sync(seq: 2);
    await k.sync();
    expect(k.recipes.map((r) => r.name), ['Eins', 'Zwei']);
    // Sein Update nennt zum ersten Mal eine Kennung: kein Anlass, etwas zu verwerfen
    server.epoch = 'eins';
    await k.save(null, RecipeDraft(name: 'Drei'));
    await k.sync();
    expect(k.recipes.map((r) => r.name), ['Drei', 'Eins', 'Zwei']);
  });

  test('Kontowechsel auf demselben Server: Persönliches bleibt beim alten Konto', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(recipes: [onServer('suppe-0001', 'Suppe')]);
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    // Ab hier liefert der Server nichts Neues mehr
    server.changes = FakeServer.sync(seq: 2);
    k
      ..mark('suppe-0001', favorite: true, rating: 5)
      ..cooked('suppe-0001');
    await k.sync();
    expect(server.sent('POST /sync/mark'), hasLength(1));

    server.requests.clear();
    k.connect(server.api, key: 'server|2');
    await k.sync();
    expect(server.sent('POST /sync/mark'), isEmpty);
    final soup = k.recipe('suppe-0001')!;
    expect((soup.favorite, soup.rating, soup.cookedCount, soup.lastCooked), (false, null, 0, null));

    // Ein anderer Server bekommt wie bisher alles, auch das Persönliche
    k.mark('suppe-0001', favorite: true);
    await k.sync();
    server.requests.clear();
    k.connect(server.api, key: 'anderer|1');
    await k.sync();
    expect((server.sent('POST /sync/mark').single! as Map)['favorite'], isTrue);
  });

  test('Reihenfolge der Kategorien: ohne Verbindung geändert, kommt nach', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(categories: ['Suppen', 'Salate', 'Kuchen']);
    final (k, dir) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    expect(k.allCategories, ['Suppen', 'Salate', 'Kuchen']);

    server.answer = (request, _) => request == 'PUT /categories' ? (503, {'code': 'unavailable'}) : null;
    k.orderCategories(['Kuchen', 'Suppen', 'Salate']);
    await k.sync();
    expect(k.syncState, SyncState.error);
    expect(k.allCategories, ['Kuchen', 'Suppen', 'Salate']);

    // Auch über einen Neustart der App hinweg
    await k.flush();
    final again = await Kitchen.withFiles(await LocalFiles.at(dir));
    server
      ..answer = null
      ..requests.clear();
    again.connect(server.api, key: 'server|1');
    await again.sync();
    expect(server.sent('PUT /categories'), [
      [3, 1, 2],
    ]);
    expect(again.syncState, SyncState.idle);
  });

  test('Reihenfolge der Kategorien: ohne Bearbeitungsrecht gilt wieder die des Servers', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(categories: ['Suppen', 'Salate']);
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    server.answer = (request, _) => request == 'PUT /categories' ? (403, {'code': 'forbidden'}) : null;
    k.orderCategories(['Salate', 'Suppen']);
    await k.sync();

    k.connect(server.api, key: 'server|1', canEdit: false);
    await k.sync();
    server.changes = FakeServer.sync(seq: 2, categories: ['Suppen', 'Salate', 'Kuchen']);
    await k.sync();
    expect(k.lastError, isNull);
    expect(k.allCategories, ['Suppen', 'Salate', 'Kuchen']);
  });

  test('Wochenplan: lehnt der Server ab (kein Bearbeitungsrecht), gilt sein Plan', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(
      plan: [
        {'uid': 'plan-0001', 'day': '2026-12-21', 'meal': 'dinner', 'note': 'Vom Server'},
      ],
    );
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    // Noch nicht gesendet: ein eigener Eintrag und eine Löschung
    k
      ..addToPlan(day: '2026-12-22', meal: Meal.lunch, note: 'Eigener Eintrag')
      ..removePlan('plan-0001');
    server
      ..answer = ((request, _) => request == 'POST /sync/plan' ? (403, {'code': 'forbidden'}) : null)
      ..requests.clear();
    await k.sync();
    expect((k.syncState, k.lastError), (SyncState.idle, null));
    expect(k.plan('2026-12-01', '2026-12-31').map((e) => e.note), ['Vom Server']);
    expect(pushes(server), ['POST /sync/plan'], reason: 'ein Versuch, danach ist nichts mehr vorgemerkt');

    server.requests.clear();
    await k.sync();
    expect(pushes(server), isEmpty);
  });

  test('Ein Foto, das der Server ablehnt, hält den Abgleich nicht auf und wird neu geschickt', () async {
    final server = await FakeServer.start();
    final (k, _) = await device();
    final photo = await k.addImage(File('test/foto.jpg').readAsBytesSync());
    final withPhoto = await k.save(null, RecipeDraft(name: 'Mit Foto', image: photo));
    final plain = await k.save(null, RecipeDraft(name: 'Ohne Foto'));
    bool refuses(Object? body) => (body as Map?)?['uid'] == withPhoto.id;
    server.answer = (request, body) => switch (request) {
      _ when request == 'PUT /images/$photo' => (400, {'code': 'invalid_image'}),
      'POST /sync/recipe' when refuses(body) => (400, {'code': 'invalid_image'}),
      _ => null,
    };
    k.connect(server.api, key: 'server|1');
    await k.sync();
    expect((k.syncState, k.lastError), (SyncState.error, 'invalid_image: Mit Foto'));
    expect(server.sent('POST /sync/recipe').map((b) => (b as Map)['uid']), contains(plain.id));
    expect(server.paths, contains('GET /sync'));

    // Der Server nimmt es jetzt an: Das Foto geht noch einmal hoch, erst dann das Rezept
    server
      ..answer = null
      ..requests.clear();
    await k.sync();
    expect(server.paths.where((p) => p.contains('/images/') || p == 'POST /sync/recipe'), [
      'PUT /images/$photo',
      'POST /sync/recipe',
    ]);
    expect((k.syncState, k.lastError), (SyncState.idle, null));
  });

  test('Rezept anderswo gelöscht: ein eigener Plan-Eintrag dazu verschwindet mit', () async {
    final server = await FakeServer.start();
    server.changes = FakeServer.sync(recipes: [onServer('suppe-0001', 'Suppe')]);
    final (k, _) = await device();
    k.connect(server.api, key: 'server|1');
    await k.sync();
    k
      ..addToPlan(day: '2026-12-21', meal: Meal.dinner, recipeId: 'suppe-0001')
      ..addToPlan(day: '2026-12-21', meal: Meal.lunch, note: 'Reste');
    server
      // Der Server kennt das Rezept nicht mehr und nimmt den Eintrag nicht an
      ..answer = ((request, body) =>
          request == 'POST /sync/plan' && ((body! as Map)['entry'] as Map)['recipe_uid'] != null
          ? (404, {'code': 'recipe_not_found'})
          : null)
      ..changes = FakeServer.sync(seq: 2, deletedRecipes: ['suppe-0001']);
    await k.sync();
    expect(k.recipe('suppe-0001'), isNull);
    expect(k.plan('2026-12-21', '2026-12-21').map((e) => e.note), ['Reste']);
  });
}
