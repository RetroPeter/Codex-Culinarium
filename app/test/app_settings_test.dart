import 'dart:async';

import 'package:codex_culinarium/core/app_settings.dart';
import 'package:codex_culinarium/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

/// Abgleich der Einstellungen mit dem Konto, gegen einen nachgebauten Server
void main() {
  /// Konto, wie `GET /me` es liefert
  Map<String, Object?> account({String? url, String? code}) => {
    'id': 1,
    'username': 'peter',
    'goodslist_url': url,
    'goodslist_code': code,
  };

  test('GoodsList: nur ein nie abgeglichenes Gerät gibt seine Werte einem leeren Konto mit', () async {
    SharedPreferences.setMockInitialValues({'goods_url': 'nas:8080', 'goods_code': 'abc'});
    final server = await FakeServer.start();
    var me = account();
    server.answer = (request, _) => request.endsWith(' /me') ? (200, me) : null;
    final settings = await AppSettings.load();
    await settings.connect(Repository(server.api));
    expect(server.sent('PATCH /me'), [
      {'goodslist_code': 'abc', 'goodslist_url': 'nas:8080', 'goodslist_author': 'Codex Culinarium'},
    ]);

    // Auf einem anderen Gerät gelöscht (oder ein anderes Konto): Das leere Konto gilt
    server.requests.clear();
    await settings.refresh();
    expect(server.sent('PATCH /me'), isEmpty);
    expect((settings.goodsUrl, settings.goodsCode), ('', ''));

    // Und was im Konto steht, kommt aufs Gerät
    me = account(url: 'https://liste.example', code: 'xyz');
    await settings.refresh();
    expect((settings.goodsUrl, settings.goodsCode), ('https://liste.example', 'xyz'));
  });

  test('GoodsList: ein neu aufgesetzter Server löscht sie nicht, er bekommt sie', () async {
    SharedPreferences.setMockInitialValues({});
    final server = await FakeServer.start();
    server.answer = (request, _) => request.endsWith(' /me') ? (200, account()) : null;
    final settings = await AppSettings.load();
    await settings.connect(Repository(server.api));
    await settings.setGoods(url: 'nas:8080', code: 'abc', author: 'Peter');

    server
      ..id = 'datenbank-2'
      ..requests.clear();
    await settings.refresh();
    expect((settings.goodsUrl, settings.goodsCode), ('nas:8080', 'abc'));
    expect(server.sent('PATCH /me'), [
      {'goodslist_code': 'abc', 'goodslist_url': 'nas:8080', 'goodslist_author': 'Peter'},
    ]);

    // Auf demselben Server gilt danach wieder das Konto
    await settings.refresh();
    expect(settings.goodsUrl, '');
  });

  test('Während der Abfrage umgestellt: der neue Wert springt nicht zurück', () async {
    SharedPreferences.setMockInitialValues({});
    final server = await FakeServer.start();
    server.answer = (request, _) => switch (request) {
      'GET /me' => (200, account()),
      'GET /me/preferences' => (200, {'mealplan': true}),
      _ => null,
    };
    Future<void> arrived(String request) async {
      while (!server.paths.contains(request)) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    final settings = await AppSettings.load();
    await settings.connect(Repository(server.api));
    expect(settings.mealplan, isTrue);

    // Die Antwort mit dem alten Wert ist unterwegs, während hier umgestellt und gespeichert wird
    server.requests.clear();
    final hold = server.holds['GET /me/preferences'] = Completer<void>();
    final refresh = settings.refresh();
    await arrived('GET /me/preferences');
    await settings.setMealplan(false);
    await arrived('PATCH /me/preferences');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    hold.complete();
    await refresh;
    expect(settings.mealplan, isFalse);
  });
}
