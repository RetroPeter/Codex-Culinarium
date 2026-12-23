import 'dart:convert';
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

  test('beschädigte Datei: Lesbares bleibt, das Original wird beiseitegelegt', () async {
    final dir = await Directory.systemTemp.createTemp('rz-kaputt');
    final db = File('${dir.path}/daten.json');
    final k = await Kitchen.withFiles(await LocalFiles.at(dir));
    for (final n in ['A', 'B', 'C']) {
      await k.save(null, RecipeDraft(name: n));
    }
    await k.flush();
    final j = jsonDecode(await db.readAsString()) as Json;
    ((j['recipes'] as List)[1] as Json)['recipe'] = 'kaputt';
    await db.writeAsString(jsonEncode(j));

    Future<List<File>> copies() async => [
      await for (final f in dir.list())
        if (f is File && f.path.contains('daten-defekt-')) f,
    ];
    final again = await Kitchen.withFiles(await LocalFiles.at(dir));
    expect([for (final r in again.recipes) r.name], ['A', 'C']);
    await again.flush();
    expect(await (await copies()).single.readAsString(), jsonEncode(j));

    await db.writeAsBytes([0x7b, 0xff, 0xfe]);
    expect((await Kitchen.withFiles(await LocalFiles.at(dir))).recipes, isEmpty);
    expect(await copies(), hasLength(2));
  });

  test('Fotos, die kein Rezept mehr braucht, verschwinden beim nächsten Start', () async {
    final dir = await Directory.systemTemp.createTemp('rz-fotos');
    final k = await Kitchen.withFiles(await LocalFiles.at(dir));
    final used = await k.addImage([1]);
    final unused = await k.addImage([2]);
    await k.save(null, RecipeDraft(name: 'Mit Foto', image: used));
    await k.flush();
    final again = await Kitchen.withFiles(await LocalFiles.at(dir));
    expect((again.imagePath(used) != null, again.imagePath(unused) != null), (true, false));
  });

  test('geändertes Foto kommt an, auch wenn es mit 1.0.10 hängen geblieben ist', () async {
    final dir = await Directory.systemTemp.createTemp('rz-foto');
    var a = await Kitchen.withFiles(await LocalFiles.at(dir));
    final b = await device('foto-b');
    final photo = await File('test/foto.jpg').readAsBytes();
    a.connect(await login(), key: 'k');
    b.connect(await login(), key: 'k');
    await Future.wait([a.sync(), b.sync()]);
    final r = await a.save(null, RecipeDraft(name: 'Foto ${dir.path.hashCode}'));
    await a.sync();

    final first = await a.addImage(photo);
    await a.save(r.id, RecipeDraft.fromRecipe(a.recipe(r.id)!)..image = first);
    await a.sync();
    expect((a.syncState, a.lastError), (SyncState.idle, null));
    await b.sync();
    expect(b.recipe(r.id)!.image, first);

    // So hat 1.0.10 es hinterlassen: auf dem Gerät neu, angeblich schon abgeglichen
    final second = await a.addImage(photo);
    await a.save(r.id, RecipeDraft.fromRecipe(a.recipe(r.id)!)..image = second);
    a.connect(null);
    await a.flush();
    final db = File('${dir.path}/daten.json');
    final j = jsonDecode(await db.readAsString()) as Json..['format'] = 1;
    for (final s in j['recipes'] as List) {
      (s as Json)
        ..['dirty'] = false
        ..['image_on_server'] = true;
    }
    await db.writeAsString(jsonEncode(j));
    a = await Kitchen.withFiles(await LocalFiles.at(dir));
    a.connect(await login(), key: 'k');
    await a.sync();
    await a.sync();
    await b.sync();
    expect(b.recipe(r.id)!.image, second);
    await a.flush();
    expect((jsonDecode(await db.readAsString()) as Json)['format'], 2);
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Weiterarbeiten während des Abgleichs: nichts geht verloren', () async {
    final a = await device('waehrend');
    void Function(String path)? during;
    final proxy = await HttpServer.bind('127.0.0.1', 0);
    final client = HttpClient();
    proxy.listen((q) async {
      final body = await q.fold<List<int>>([], (x, y) => x..addAll(y));
      final out = await client.openUrl(q.method, Uri.parse('$url${q.uri}'));
      q.headers.forEach((k, v) {
        if (k != 'host' && k != 'content-length') out.headers.set(k, v);
      });
      out
        ..contentLength = body.length
        ..add(body);
      final p = await out.close();
      final answer = await p.fold<List<int>>([], (x, y) => x..addAll(y));
      during?.call(q.uri.path);
      q.response
        ..statusCode = p.statusCode
        ..headers.contentType = p.headers.contentType
        ..add(answer);
      await q.response.close();
    });
    addTearDown(() => proxy.close(force: true));
    addTearDown(client.close);
    final api = Api('http://127.0.0.1:${proxy.port}');
    await login();
    await api.signIn('/auth/login', {'username': 'peter', 'password': 'geheim123'});

    final edited = await a.save(null, RecipeDraft(name: 'Alt'));
    final gone = await a.save(null, RecipeDraft(name: 'Wird gelöscht'));
    a.mark(edited.id, rating: 3);
    a.addToPlan(day: '2026-12-21', meal: Meal.dinner, note: 'alt');
    final entry = a.plan('2026-12-21', '2026-12-21').single.id;
    final open = {'/sync/recipe', '/sync/mark', '/sync/plan'};
    during = (path) {
      if (!open.remove(path.replaceFirst('/api/v1', ''))) return;
      switch (path) {
        case '/api/v1/sync/recipe':
          a.save(edited.id, RecipeDraft(name: 'Neu'));
          a.delete(gone.id);
        case '/api/v1/sync/mark':
          a.mark(edited.id, rating: 5);
        case '/api/v1/sync/plan':
          a.updatePlan(entry, note: 'neu');
      }
    };
    a.connect(api, key: 'k');
    await a.sync();
    expect(open, isEmpty);
    await a.sync();
    final b = await device('waehrend-b');
    b.connect(await login(), key: 'k');
    await b.sync();
    for (final k in [a, b]) {
      expect((k.recipe(edited.id)!.name, k.recipe(edited.id)!.rating), ('Neu', 5));
      expect(k.recipe(gone.id), isNull);
      expect(k.plan('2026-12-21', '2026-12-21').singleWhere((e) => e.id == entry).note, 'neu');
      expect(k.conflicts, isEmpty);
    }
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Offener Editor: eine inzwischen abgeholte Fassung wird nicht still überschrieben', () async {
    final a = await device('editor-a');
    final b = await device('editor-b');
    a.connect(await login(), key: 'k');
    b.connect(await login(), key: 'k');
    await Future.wait([a.sync(), b.sync()]);
    // Schlagwörter kommen sortiert zurück: das allein ist keine neue Fassung
    final base = await a.save(null, RecipeDraft(name: 'Offen', tags: ['z', 'a']));
    await a.sync();
    await a.save(base.id, RecipeDraft.fromRecipe(base)..notes = 'eins', base: base);
    expect(a.conflicts, isEmpty);
    await a.sync();
    await b.sync();

    final opened = a.recipe(base.id)!;
    await b.save(base.id, RecipeDraft.fromRecipe(b.recipe(base.id)!)..notes = 'von B');
    await b.sync();
    await a.sync();
    await a.save(base.id, RecipeDraft.fromRecipe(opened)..notes = 'von A', base: opened);
    await a.sync();
    expect((a.conflicts[base.id]!.mine!.notes, a.conflicts[base.id]!.server!.notes), ('von A', 'von B'));
    await a.resolve(base.id, keepMine: true);
    await a.sync();
    await b.sync();
    expect(b.recipe(base.id)!.notes, 'von A');
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Lehnt der Server ein Rezept ab, steht das da und das Rezept bleibt vorgemerkt', () async {
    final a = await device('abgelehnt');
    a.connect(await login(), key: 'k');
    final r = await a.save(null, RecipeDraft(name: 'Link', sourceUrl: 'ftp://x'));
    await a.sync();
    expect((a.syncState, a.lastError), (SyncState.error, 'invalid_url: Link'));
    await a.save(r.id, RecipeDraft(name: 'Link'));
    await a.sync();
    expect((a.syncState, a.lastError), (SyncState.idle, null));
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Kategorien: Löschen, Umbenennen und Anlegen gelten auf allen Geräten', () async {
    final a = await device('kat-a');
    final b = await device('kat-b');
    final tag = '${DateTime.now().microsecondsSinceEpoch}';
    final (old, renamed, empty) = ('Alt $tag', 'Neu $tag', 'Leer $tag');
    a.connect(await login(), key: 'k');
    await a.sync();
    final r = await a.save(null, RecipeDraft(name: 'Kat $tag', category: old));
    a.addCategory(empty);
    await a.sync();
    b.connect(await login(), key: 'k');
    await b.sync();
    expect(b.allCategories, containsAll([old, empty]));

    // Auch wenn das andere Gerät die alte Liste noch hat
    a
      ..renameCategory(old, renamed)
      ..deleteCategory(empty);
    await a.sync();
    await a.sync();
    await b.sync();
    for (final k in [a, b]) {
      expect(k.allCategories, contains(renamed));
      expect(k.allCategories.toSet().intersection({old, empty}), isEmpty);
      expect(k.recipe(r.id)!.category, renamed);
      expect(k.conflicts, isEmpty);
    }

    // Umbenennen auf einen vorhandenen Namen führt zusammen
    b.addCategory(empty);
    b.renameCategory(renamed, empty);
    expect(b.allCategories.where((c) => c == empty), hasLength(1));
    await b.sync();
    await a.sync();
    expect((a.recipe(r.id)!.category, a.allCategories.contains(renamed)), (empty, false));
    a.deleteCategory(empty);
    await a.sync();
    await b.sync();
    expect((b.recipe(r.id)!.category, b.allCategories.contains(empty)), (null, false));
  }, skip: url == null ? 'CULINARIUM_TEST_URL fehlt' : null);

  test('Kategorien mit einem Server vor 1.0.11: gilt hier und wird nach seinem Update nachgeholt', () async {
    var updated = false;
    final got = <Object?>[];
    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    server.listen((q) async {
      final body = await utf8.decodeStream(q);
      final path = q.uri.path.replaceFirst('/api/v1', '');
      final known = path != '/sync/category' || updated;
      if (known && q.method == 'POST') got.add(jsonDecode(body));
      q.response
        ..statusCode = known ? 200 : 404
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(switch (path) {
            '/system' => {'name': 'Codex Culinarium Server', 'version': '1.0.10'},
            '/sync' => {
              'seq': 1,
              for (final k in ['recipes', 'deleted_recipes', 'plan', 'deleted_plan', 'marks']) k: <Object>[],
              'categories': [
                {'name': 'Suppen'},
                {'name': 'Salate'},
              ],
            },
            _ => {'code': 'not_found'},
          }),
        );
      await q.response.close();
    });
    final dir = await Directory.systemTemp.createTemp('rz-kat');
    var k = await Kitchen.withFiles(await LocalFiles.at(dir));
    final api = Api('http://127.0.0.1:${server.port}');
    k.connect(api, key: 'k');
    await k.sync();
    k.deleteCategory('Suppen');
    await k.sync();
    expect(k.allCategories, ['Salate']);
    expect(k.syncState, SyncState.idle);
    await k.flush();
    k = await Kitchen.withFiles(await LocalFiles.at(dir));
    updated = true;
    k.connect(api, key: 'k');
    await k.sync();
    await k.sync();
    expect(got, [
      {'from': 'Suppen', 'to': null},
    ]);
  });
}
