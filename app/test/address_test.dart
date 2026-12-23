import 'dart:io';

import 'package:codex_culinarium/core/address.dart';
import 'package:codex_culinarium/core/api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('http nur im lokalen Netz', () {
    for (final h in [
      '192.168.178.30:4040', '10.0.0.5', '172.16.0.1', '172.31.255.1', '100.64.0.1:4040', '127.0.0.1:4040',
      '169.254.1.1', 'localhost:4040', 'diskstation', 'diskstation.local:4040', 'nas.internal',
      'nas.lan', 'NAS.Home.Arpa', '[fd00::1]:4040', '[fe80::1]', '[::1]', //
    ]) {
      expect(httpAllowed('http://$h'), isTrue, reason: h);
      expect(withScheme(h), 'http://$h');
    }
    for (final h in [
      'kochen.example.de', '8.8.8.8:4040', '172.32.0.1', '100.128.0.1', '192.169.0.1', '134744072', '0x08080808',
      '8.2056', '[2001:db8::1]', 'nas.fritz.box', 'nas.home', '192.168.1.1.example.de', 'local.example.com', //
    ]) {
      expect(httpAllowed('http://$h'), isFalse, reason: h);
      expect(httpAllowed('https://$h'), isTrue, reason: h);
      expect(withScheme(h), 'https://$h');
    }
    expect(httpAllowed('http://192.168.1.5@example.de'), isFalse);
    expect(httpAllowed('ftp://192.168.1.5'), isFalse);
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
      'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=nas', //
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

  test('Api schickt nichts unverschlüsselt ins Internet', () async {
    final api = Api('http://kochen.example.de')..useTokens(const Tokens('a', 'r'));
    final refused = throwsA(isA<ApiException>().having((e) => e.code, 'code', 'https_required'));
    await expectLater(api.get<Object>('/me'), refused);
    await expectLater(api.upload<Object>('/images', [1]), refused);
    await expectLater(api.signIn('/auth/login', {'password': 'x'}), refused);
  });
}
