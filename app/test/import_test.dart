import 'package:flutter_test/flutter_test.dart';
import 'package:codex_culinarium/data/page_import.dart';
import 'package:codex_culinarium/data/recipe_parser.dart';

void main() {
  test('Foto aus Rezeptangaben, Vorschaubild als zweiter Versuch', () {
    const html = '''<html><head><meta property="og:image" content="https://img.example.org/og.jpg">
<script type="application/ld+json">{"@context":"https://schema.org","@type":"Recipe","name":"Bohnen mit Speck",
"image":"https:\\/\\/img.chefkoch-cdn.de\\/rezepte\\/1\\/bilder\\/2\\/crop-960x720\\/bohnen.jpg",
"recipeIngredient":["500 g Bohnen"],"recipeInstructions":"Kochen."}</script></head></html>''';
    final p = parsePage(html, Uri.parse('https://www.chefkoch.de/rezepte/1/x.html'))!;
    expect(p.images, [
      'https://img.chefkoch-cdn.de/rezepte/1/bilder/2/crop-960x720/bohnen.jpg',
      'https://img.example.org/og.jpg',
    ]);
  });

  test('ohne Foto in den Rezeptangaben: Vorschaubild', () {
    const html = '''<meta property="og:image" content="/bild.jpg">
<script type="application/ld+json">{"@type":"Recipe","name":"X","recipeIngredient":["1 Ei"]}</script>''';
    expect(parsePage(html, Uri.parse('https://a.de/r'))!.images, ['https://a.de/bild.jpg']);
  });

  test('Bildformat an den ersten Bytes', () {
    expect(imageFormat([0xFF, 0xD8, 0xFF, 0xE0]), 'jpeg');
    expect(imageFormat([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]), 'webp');
    expect(imageFormat([0, 0, 0, 0x1C, ...'ftypavif'.codeUnits]), 'avif');
    expect(imageFormat('<!doctype html>'.codeUnits), isNull);
  });

  test('Chefkoch-Zutatenzeilen', () {
    String show(String s) {
      final i = parseIngredient(s);
      return '${i.amount}|${i.unit}|${i.food}|${i.note}';
    }

    expect(show('1,00 Dose/n Tomaten , stückige'), '1.0|Dose|Tomaten|stückige');
    expect(show('3,00 Zehe/n Knoblauch '), '3.0|Zehe|Knoblauch|');
    expect(show('1,00 Knoblauchzehe(n) , zerdrückt'), '1.0||Knoblauchzehe|zerdrückt');
    expect(show('1,00 Prise(n) Salz'), '1.0|Prise|Salz|');
    expect(
      show('500,00 g Hähnchenbrustfilet(s) , in Würfel geschnitten'),
      '500.0|g|Hähnchenbrustfilet|in Würfel geschnitten',
    );
  });
}
