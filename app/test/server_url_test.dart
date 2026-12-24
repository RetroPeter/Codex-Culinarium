import 'dart:convert';
import 'dart:io';

import 'package:codex_culinarium/core/server_url.dart';
import 'package:codex_culinarium/core/api.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/shopping.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemeinsame Testadressen (in allen Projekten dieselbe Datei)', () {
    final list = jsonDecode(File('../testdata/server-addresses.json').readAsStringSync()) as Map<String, dynamic>;
    for (final Map<String, dynamic> c in list['hosts'] as List) {
      expect(isLocalHost(c['host'] as String), c['local'], reason: 'host "${c['host']}"');
    }
    for (final Map<String, dynamic> c in list['urls'] as List) {
      expect(serverAllowed(c['url'] as String), c['allowed'], reason: 'url "${c['url']}"');
    }
    for (final Map<String, dynamic> c in list['candidates'] as List) {
      expect(serverCandidates(c['input'] as String), c['urls'], reason: 'input "${c['input']}"');
    }
  });

  test('http nur im lokalen Netz', () {
    for (final h in [
      '192.168.178.30:4040',
      '10.0.0.5',
      '172.16.0.1',
      '172.31.255.1',
      '100.64.0.1:4040',
      '127.0.0.1:4040',
      '169.254.1.1',
      'localhost:4040',
      'diskstation',
      'diskstation.local:4040',
      'nas.internal',
      'nas.lan', 'NAS.Home.Arpa', '[fd00::1]:4040', '[fe80::1]', '[::1]', //
    ]) {
      expect(serverAllowed('http://$h'), isTrue, reason: h);
      expect(withScheme(h), 'http://$h');
    }
    for (final h in [
      'kochen.example.de',
      '8.8.8.8:4040',
      '172.32.0.1',
      '100.128.0.1',
      '192.169.0.1',
      '134744072',
      '0x08080808',
      '8.2056',
      '[2001:db8::1]',
      'nas.fritz.box',
      'nas.home',
      '192.168.1.1.example.de',
      'local.example.com', //
    ]) {
      expect(serverAllowed('http://$h'), isFalse, reason: h);
      expect(serverAllowed('https://$h'), isTrue, reason: h);
      expect(withScheme(h), 'https://$h');
    }
    expect(serverAllowed('http://192.168.1.5@example.de'), isFalse);
    expect(serverAllowed('ftp://192.168.1.5'), isFalse);
    expect(withScheme(' http://192.168.1.5:4040/ '), 'http://192.168.1.5:4040');
  });

  test('Ohne Angabe erst https, dann http; Angaben bleiben', () {
    expect(serverCandidates(' 192.168.1.10:4040/ '), ['https://192.168.1.10:4040', 'http://192.168.1.10:4040']);
    expect(serverCandidates('kochen.example.de'), ['https://kochen.example.de']);
    expect(serverCandidates('http://192.168.1.10:4040'), ['http://192.168.1.10:4040']);
    expect(serverCandidates('  '), isEmpty);
  });

  test('Ausprobieren: http-Server, https-Server mit fremdem Zertifikat, stummer Port, niemand', () async {
    final plain = await HttpServer.bind('127.0.0.1', 0);
    plain.listen((r) => r.response.close());
    expect(await findServer('127.0.0.1:${plain.port}', '/x'), 'http://127.0.0.1:${plain.port}');

    // Selbst ausgestelltes Zertifikat: kein Ausweichen auf http
    final dir = await Directory.systemTemp.createTemp('zert');
    final made = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-days',
      '2',
      '-subj',
      '/CN=nas', //
      '-keyout', '${dir.path}/k.pem', '-out', '${dir.path}/c.pem',
    ]);
    expect(made.exitCode, 0);
    final tls = await HttpServer.bindSecure(
      '127.0.0.1',
      0,
      SecurityContext()
        ..useCertificateChain('${dir.path}/c.pem')
        ..usePrivateKey('${dir.path}/k.pem'),
    );
    tls.listen((r) => r.response.close(), onError: (_) {});
    Matcher code(String c) => throwsA(isA<ApiException>().having((e) => e.code, 'code', c));
    await expectLater(findServer('127.0.0.1:${tls.port}', '/x'), code('certificate_untrusted'));
    await expectLater(Api('https://127.0.0.1:${tls.port}').get<Object>('/me'), code('certificate_untrusted'));

    // Nimmt die Verbindung an, antwortet aber nie
    final mute = await ServerSocket.bind('127.0.0.1', 0);
    mute.listen((_) {});
    final watch = Stopwatch()..start();
    await expectLater(findServer('127.0.0.1:${mute.port}', '/x'), code('network'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    await expectLater(findServer('  ', '/x'), code('invalid_url'));
    await plain.close(force: true);
    await tls.close(force: true);
    await mute.close();
    await dir.delete(recursive: true);
  });

  test('Nur ein Codex Culinarium Server wird angenommen, vorher gehen keine Zugangsdaten raus', () async {
    final seen = <String>[];
    Future<HttpServer> server(int status, String type, String body) async {
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        seen.add('${r.method} ${r.uri.path} ${r.headers.value('authorization') ?? ''}'.trim());
        await r.drain<void>();
        r.response
          ..statusCode = status
          ..headers.contentType = ContentType.parse(type)
          ..write(body);
        await r.response.close();
      });
      addTearDown(() => s.close(force: true));
      return s;
    }

    Matcher code(String c) => throwsA(isA<ApiException>().having((e) => e.code, 'code', c));
    const path = '/api/v1/system';
    Future<Map<String, dynamic>> open(String raw) async =>
        Api(await findServer(raw, path, accept: Api.isCulinarium)).system();

    final own = await server(200, 'application/json', '{"name":"Codex Culinarium Server","version":"1.0.10"}');
    expect((await open('127.0.0.1:${own.port}'))['version'], '1.0.10');

    seen.clear();
    for (final (status, type, body) in [
      (200, 'application/json', '{"name":"Cartarium Server","version":"1.0.12","setup_required":false}'),
      (200, 'application/json', '{"items":[]}'),
      (200, 'application/json', '[]'),
      (200, 'application/json', 'kaputt'),
      (200, 'text/html', '<html></html>'),
      (301, 'text/html', ''),
      (404, 'application/json', '{"code":"not_found"}'),
    ]) {
      final s = await server(status, type, body);
      final reason = '$status $body';
      await expectLater(open('127.0.0.1:${s.port}'), code('wrong_server'), reason: reason);
      final api = Api('http://127.0.0.1:${s.port}')..useTokens(const Tokens('geheim', 'r'));
      await expectLater(api.get<Object>('/me'), code('wrong_server'), reason: reason);
      await expectLater(api.upload<Object>('/images', [1]), code('wrong_server'), reason: reason);
      await expectLater(api.signIn('/auth/login', {'password': 'x'}), code('wrong_server'), reason: reason);
    }
    expect(seen.toSet(), {'GET $path'});

    final busy = await server(503, 'text/plain', '');
    await expectLater(open('http://127.0.0.1:${busy.port}'), code('http_503'));
    final free = await ServerSocket.bind('127.0.0.1', 0);
    final port = free.port;
    await free.close();
    await expectLater(open('127.0.0.1:$port'), code('network'));
  });

  test('Listencode und Zutaten gehen nur an GoodsList', () async {
    final seen = <String>[];
    Future<String> server(int status, String body) async {
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        seen.add('${r.method} ${r.uri.path} ${r.headers.value('x-goodslist-list')}');
        await r.drain<void>();
        r.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(r.uri.path == '/items' ? '{"created":[{"id":1}],"skipped":0}' : body);
        await r.response.close();
      });
      addTearDown(() => s.close(force: true));
      return 'http://127.0.0.1:${s.port}';
    }

    Matcher code(String c) => throwsA(isA<ApiException>().having((e) => e.code, 'code', c));
    final k = await Kitchen.withFiles(await LocalFiles.at(await Directory.systemTemp.createTemp('rz-goods')));
    var url = '';
    k.goodsTarget = () => GoodsTarget(url, 'geheim', 'Test');

    for (final (status, body) in [
      (200, '{"name":"Cartarium Server","version":"1","words_hash":"ab"}'),
      (200, '{"version":"1.5.5"}'),
      (200, '<html></html>'),
      (302, ''),
      (404, '{}'),
    ]) {
      url = await server(status, body);
      await expectLater(k.sendToShopping([('Mehl', '')]), code('wrong_goodslist'), reason: '$status $body');
    }
    expect(k.pendingShopping, 0);

    // Nicht erreichbar: merken und erst nachsenden, wenn sich GoodsList meldet
    url = await server(503, '');
    expect(await k.sendToShopping([('Mehl', '1 kg')]), (0, 0, 1));
    url = await server(200, '{}');
    expect(await k.flushShopping(), 0);
    expect(k.pendingShopping, 1);
    expect(seen.toSet(), {'GET /info null'});
    url = await server(200, '{"name":"GoodsList"}');
    expect(await k.flushShopping(), 1);
    expect(seen.last, 'POST /items geheim');

    // Zweimal zugleich nachsenden (Abgleich und Einstellungsseite): alles kommt genau einmal an
    url = await server(503, '');
    for (final food in ['Mehl', 'Salz', 'Eier']) {
      await k.sendToShopping([(food, '')]);
    }
    url = await server(200, '{"name":"GoodsList"}');
    seen.clear();
    expect(await Future.wait([k.flushShopping(), k.flushShopping()]), [3, 3]);
    expect(seen.where((r) => r.startsWith('POST')), hasLength(3));
    expect(k.pendingShopping, 0);

    // Server vor 1.5.6
    url = await server(200, '{"version":"1.5.5","words_hash":"ab"}');
    expect(await k.sendToShopping([('Salz', '')]), (1, 0, 0));
  });

  test('Api schickt nichts unverschlüsselt ins Internet', () async {
    final api = Api('http://kochen.example.de')..useTokens(const Tokens('a', 'r'));
    final refused = throwsA(isA<ApiException>().having((e) => e.code, 'code', 'https_required'));
    await expectLater(api.get<Object>('/me'), refused);
    await expectLater(api.upload<Object>('/images', [1]), refused);
    await expectLater(api.signIn('/auth/login', {'password': 'x'}), refused);
  });
}
