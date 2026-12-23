import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/core/pdf_font.dart';
import 'package:codex_culinarium/core/print_recipe.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:codex_culinarium/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Brüche ohne Bruchzeichen', () {
    expect(printable('½ TL'), '1/2 TL');
    expect(printable('1½–2¼ EL'), '1 1/2–2 1/4 EL');
    expect(printable('⅓ Tasse, 200 g'), '1/3 Tasse, 200 g');
  });

  test('Buchstabenbreiten stehen direkt in der Schrift', () async {
    final dir = await Directory.systemTemp.createTemp('pdf');
    const r = Recipe(
      id: 'x',
      name: 'Braten-Gulasch mit ½ Liter Soße',
      servings: 4,
      ingredients: [
        Ingredient(amount: 0.5, unit: 'TL', food: 'Senf'),
        Ingredient(amount: 600, unit: 'g', food: 'Schweinegulasch'),
      ],
      steps: [Step('Das Schmalz in einer tiefen Pfanne erhitzen.')],
    );
    final pdf = await recipePdf(r, kitchen: await Kitchen.withFiles(await LocalFiles.at(dir)), l: LDe());
    final text = latin1.decode(pdf);
    expect(RegExp(r'/W\s*\[\s*0\s*\[').allMatches(text).length, 3);
    expect(text, isNot(matches(RegExp(r'/W\s*\[\s*0 \d+ 0 R'))));
    final out = Platform.environment['CULINARIUM_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });

  test('Seitenbild wird zur Seite', () async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    final pdf = latin1.decode(await pagesAsPdf([Uint8List.fromList(png), Uint8List.fromList(png)]));
    expect(pdf, contains('/Count 2'));
    expect(pdf, isNot(contains('/FontFile2')));
  });
}
