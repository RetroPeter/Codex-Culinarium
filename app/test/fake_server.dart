import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:codex_culinarium/core/api.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nachgebauter Server für Tests ohne echten Server: merkt sich jede Anfrage und antwortet, was
/// der Test vorgibt. Ohne Vorgabe meldet er sich als Codex Culinarium Server mit leerem Abgleich.
class FakeServer {
  FakeServer._(this._server);

  final HttpServer _server;

  /// Alle Anfragen als („METHODE /pfad“, JSON-Inhalt); der Pfad ohne `/api/v1`
  final requests = <(String, Object?)>[];

  /// Feste Nummer der Datenbank
  String id = 'datenbank-1';

  /// Kennung des Datenstands; null = Server, der noch keine nennt
  String? epoch = 'eins';

  /// Antwort auf `GET /sync`
  Map<String, Object?> changes = sync();

  /// Abweichende Antwort (Status, JSON) für eine Anfrage; null = die übliche
  (int, Object?)? Function(String request, Object? body)? answer;

  /// Hält die Antwort auf eine Anfrage zurück, bis der Test sie freigibt
  final holds = <String, Completer<void>>{};

  static Map<String, Object?> sync({
    int seq = 1,
    List<Map<String, Object?>> recipes = const [],
    List<String> deletedRecipes = const [],
    List<Map<String, Object?>> plan = const [],
    List<String> categories = const [],
  }) => {
    'seq': seq,
    'recipes': recipes,
    'deleted_recipes': deletedRecipes,
    'plan': plan,
    'deleted_plan': const <String>[],
    'marks': const <Object>[],
    'categories': [
      for (final c in categories) {'name': c},
    ],
  };

  static Future<FakeServer> start() async {
    final server = FakeServer._(await HttpServer.bind('127.0.0.1', 0));
    addTearDown(() => server._server.close(force: true));
    server._server.listen(server._handle);
    return server;
  }

  Api get api => Api('http://127.0.0.1:${_server.port}');

  Iterable<String> get paths => requests.map((r) => r.$1);

  /// Inhalte aller Anfragen dieser Art
  List<Object?> sent(String request) => [
    for (final r in requests)
      if (r.$1 == request) r.$2,
  ];

  Future<void> _handle(HttpRequest q) async {
    final bytes = await q.fold<List<int>>([], (all, part) => all..addAll(part));
    final request = '${q.method} ${q.uri.path.replaceFirst('/api/v1', '')}';
    Object? body;
    try {
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    } on FormatException {
      // Ein Foto
    }
    requests.add((request, body));
    await holds[request]?.future;
    final (status, json) =
        answer?.call(request, body) ??
        (200, switch (request) {
          'GET /system' => {
            'name': 'Codex Culinarium Server',
            'version': '1.6.0',
            if (epoch != null) ...{'id': id, 'sync_epoch': epoch},
          },
          'GET /sync' => changes,
          'POST /sync/recipe' => {'version': 1, 'seq': 1},
          'GET /categories' => [
            for (final (i, c) in (changes['categories']! as List).indexed) {'id': i + 1, 'name': (c as Map)['name']},
          ],
          _ => <String, Object?>{},
        });
    q.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(json));
    await q.response.close();
  }
}
