import 'dart:io';

import 'package:codex_culinarium/core/safe_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gleichzeitiges Schreiben: kein Fehler, am Ende steht der letzte Inhalt ganz', () async {
    final dir = await Directory.systemTemp.createTemp('safe_file');
    addTearDown(() => dir.delete(recursive: true));
    for (var round = 0; round < 50; round++) {
      final file = SafeFile(File('${dir.path}/daten-$round.json'));
      final long = 'a' * (200000 + round);
      final short = 'b' * 1000;
      // Früher teilten sich beide die Kopie: einer scheiterte, die Datei war ein Gemisch
      await Future.wait([file.write(long), file.write(short), file.write(long), file.write(short)]);
      expect(await file.file.readAsString(), short, reason: 'Runde $round');
      expect(File('${file.file.path}.part').existsSync(), isFalse);
    }
  });

  test('Ein gescheiterter Vorgang hält den nächsten nicht auf', () async {
    final dir = await Directory.systemTemp.createTemp('safe_file');
    addTearDown(() => dir.delete(recursive: true));
    final missing = SafeFile(File('${dir.path}/fehlt/daten.json'));
    await expectLater(missing.write('x'), throwsA(isA<FileSystemException>()));
    await Directory('${dir.path}/fehlt').create();
    await missing.write('y');
    expect(await missing.file.readAsString(), 'y');
  });
}
