import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:codex_culinarium/core/api.dart';
import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';

/// Abgleich zweier Geräte über einen echten Server (CULINARIUM_TEST_URL, frisch eingerichtet).
void main() {
  final url = Platform.environment['CULINARIUM_TEST_URL'];

  Future<Kitchen> device(String name) async => Kitchen.withFiles(
    await LocalFiles.at(Directory('${Directory.systemTemp.path}/rz-$name-${DateTime.now().microsecondsSinceEpoch}')),
  );

  Future<Api> login() async {
    final api = Api(url!);
    try {
      await api.signIn('/system/setup', {'username': 'peter', 'password': 'geheim123'});
    } on ApiException {
      await api.signIn('/auth/login', {'username': 'peter', 'password': 'geheim123'});
    }
    return api;
  }

  test('ohne Server: anlegen, suchen, planen, speichern und wieder laden', () async {
    final dir = Directory('${Directory.systemTemp.path}/rz-local-${DateTime.now().microsecondsSinceEpoch}');
    final k = await Kitchen.withFiles(await LocalFiles.at(dir));
    final r = await k.save(
      null,
      RecipeDraft(
        name: 'Kürbissuppe',
        category: 'Suppen',
        ingredients: [const Ingredient(food: 'Hokkaido-Kürbis', amount: 1, unit: 'kg')],
      ),
    );
    k.mark(r.id, favorite: true);
    k.addToPlan(day: '2026-12-21', meal: Meal.dinner, recipeId: r.id, servings: 2);
    expect(k.search('kurbis'), {r.id});
    expect(k.search('suppe hokkaido'), {r.id});
    expect(k.planIngredients('2026-12-21', '2026-12-27').single.$3, 0.5);
    await k.flush();
    final again = await Kitchen.withFiles(await LocalFiles.at(dir));
    expect(again.recipe(r.id)!.favorite, isTrue);
    expect(again.plan('2026-12-21', '2026-12-21').length, 1);
    expect(again.categories, ['Suppen']);
    k.delete(r.id);
    expect(k.plan('2026-12-21', '2026-12-21'), isEmpty, reason: 'Plan-Einträge gehen mit');
  });

  test('Nährwerte: überstehen Neustart und Abgleich, auch mit einem Server, der sie nicht kennt', () async {
    const n = Nutrition(kcal: 415, protein: 18.5, carbs: 39);
    final dir = Directory('${Directory.systemTemp.path}/rz-nutrition-${DateTime.now().microsecondsSinceEpoch}');
    final a = await Kitchen.withFiles(await LocalFiles.at(dir));
    final r = await a.save(null, RecipeDraft(name: 'Dal ${dir.path.hashCode}', nutrition: n));
    await a.flush();
    expect((await Kitchen.withFiles(await LocalFiles.at(dir))).recipe(r.id)!.nutrition, n);
    if (url == null) return;
    a.connect(await login(), key: 'k');
    await a.sync();
    await a.sync();
    expect(a.lastError, isNull);
    expect(a.recipe(r.id)!.nutrition, n);
    final b = await device('nutrition-b');
    b.connect(await login(), key: 'k');
    await b.sync();
    final knows = Platform.environment['CULINARIUM_OLD_SERVER'] == null;
    expect(b.recipe(r.id)!.nutrition, knows ? n : isNull);
  });

  test('zwei Geräte: hochladen, abholen, Konflikt mit Rückfrage, Löschen, Foto', () async {
    final apiA = await login();
    final apiB = await login();
    final a = await device('a');
    final b = await device('b');

    // Gerät A arbeitet erst ohne Server
    final soup = await a.save(
      null,
      RecipeDraft(name: 'Linsen-Dal', category: 'Hauptgerichte', steps: [const Step('15 Minuten köcheln', 900)]),
    );
    a.mark(soup.id, wantToCook: true);
    a.addToPlan(day: '2026-12-22', meal: Meal.dinner, recipeId: soup.id);
    final photo = await a.addImage(File('test/foto.jpg').readAsBytesSync());
    final extra = await a.addImage(File('test/foto.jpg').readAsBytesSync());
    final withPhoto = await a.save(null, RecipeDraft(name: 'Zwiebelkuchen', image: photo, photos: [extra]));

    a.connect(apiA, key: 'test|1');
    await a.sync();
    expect(a.syncState, SyncState.idle, reason: a.lastError);

    b.connect(apiB, key: 'test|1');
    await b.sync();
    expect(b.recipe(soup.id)!.name, 'Linsen-Dal');
    expect(b.recipe(soup.id)!.wantToCook, isTrue);
    expect(b.recipe(soup.id)!.steps.single.timerSeconds, 900);
    expect(b.plan('2026-12-22', '2026-12-22').single.recipeId, soup.id);
    expect(b.imagePath(withPhoto.image!), isNotNull, reason: 'Foto geladen');
    expect(b.recipe(withPhoto.id)!.photos, [extra]);
    expect(b.imagePath(extra), isNotNull, reason: 'weiteres Foto geladen');

    // Beide ändern dasselbe Rezept
    await a.save(soup.id, RecipeDraft(name: 'Dal von A'));
    await a.sync();
    a.connect(null); // A geht offline
    await b.save(soup.id, RecipeDraft(name: 'Dal von B'));
    await b.sync();
    expect(b.conflicts.keys, [soup.id]);
    expect(b.conflicts[soup.id]!.server!.name, 'Dal von A');
    expect(b.conflicts[soup.id]!.mine!.name, 'Dal von B');
    await b.resolve(soup.id, keepMine: true);
    await b.sync();
    expect(b.conflicts, isEmpty);

    // A kommt zurück und bekommt B's Fassung
    a.connect(apiA, key: 'test|1');
    await a.sync();
    expect(a.recipe(soup.id)!.name, 'Dal von B');

    // Löschen auf B kommt bei A an, samt Plan
    b.delete(soup.id);
    await b.sync();
    await a.sync();
    expect(a.recipe(soup.id), isNull);
    expect(a.plan('2026-12-22', '2026-12-22'), isEmpty);

    // Persönliches: neuere Änderung gewinnt
    a.mark(withPhoto.id, favorite: true);
    await a.sync();
    await b.sync();
    expect(b.recipe(withPhoto.id)!.favorite, isTrue);
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Serverwechsel und zurück: gleiche Rezepte ohne Rückfrage, geänderte mit', () async {
    final a = await device('hin');
    final same = await a.save(null, RecipeDraft(name: 'Gleich', steps: [const Step('Kochen')]));
    final gone = await a.save(null, RecipeDraft(name: 'Wird geändert'));
    a.mark(same.id, favorite: true);
    a.connect(await login(), key: 'eins');
    await a.sync();

    final foreign = await HttpServer.bind('127.0.0.1', 0);
    foreign.listen((r) async {
      await r.drain<void>();
      r.response.headers.contentType = ContentType.json;
      r.response.write('{"name":"Cartarium Server"}');
      await r.response.close();
    });
    a.connect(Api('http://127.0.0.1:${foreign.port}')..useTokens(const Tokens('x', 'y')), key: 'zwei');
    await a.sync();
    await foreign.close(force: true);
    expect((a.syncState, a.lastError), (SyncState.error, 'wrong_server'));

    await a.save(gone.id, RecipeDraft(name: 'Geändert'));
    a.connect(await login(), key: 'eins');
    await a.sync();
    expect(a.lastError, isNull);
    expect(a.conflicts.keys, [gone.id]);
    expect(a.recipe(same.id)!.favorite, isTrue);
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);
}
