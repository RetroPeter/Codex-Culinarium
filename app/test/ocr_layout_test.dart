import 'dart:ui';

import 'package:codex_culinarium/data/ocr_layout.dart';
import 'package:codex_culinarium/data/recipe_text.dart';
import 'package:flutter_test/flutter_test.dart';

OcrLine line(String t, double x, double y, double w, [double c = 95]) => OcrLine(t, Rect.fromLTWH(x, y, w, 0.02), c);

void main() {
  test('Zwei Spalten unter einer Überschrift, Mengen neben den Zutaten', () {
    final l = arrangeLines([
      line('Omas Kartoffelsuppe', 0.08, 0.05, 0.6),
      line('Zutaten', 0.08, 0.15, 0.1),
      line('Zubereitung', 0.45, 0.15, 0.2),
      line('1 kg', 0.08, 0.20, 0.05),
      line('Kartoffeln', 0.17, 0.20, 0.12),
      line('1. Kartoffeln schälen und', 0.45, 0.20, 0.45),
      line('200 ml', 0.08, 0.24, 0.07),
      line('Sahne', 0.17, 0.24, 0.08),
      line('würfeln.', 0.45, 0.24, 0.2),
      line('Salz', 0.17, 0.28, 0.05),
      line('2. Alles kochen.', 0.45, 0.28, 0.3),
    ], reorder: true);
    expect(
      [for (final x in l) x.text],
      [
        'Omas Kartoffelsuppe',
        'Zutaten',
        '1 kg Kartoffeln',
        '200 ml Sahne',
        'Salz',
        'Zubereitung',
        '1. Kartoffeln schälen und',
        'würfeln.',
        '2. Alles kochen.',
      ],
    );
    final d = draftFromLines(classifyOcr(l));
    expect(d.name, 'Omas Kartoffelsuppe');
    expect(d.ingredients.length, 3);
    expect([for (final s in d.steps) s.text], ['Kartoffeln schälen und würfeln.', 'Alles kochen.']);
  });

  test('Kurze Zutat neben einem Schritt bleibt eine Zutat', () {
    final l = arrangeLines([line('2 Möhren', 0.1, 0.2, 0.1), line('2. Butter zerlassen.', 0.35, 0.2, 0.4)]);
    expect([for (final x in l) x.text], ['2 Möhren', '2. Butter zerlassen.']);
  });

  test('Typische Lesefehler', () {
    expect(fixOcrText('1 1 Gemüsebrühe'), ('1 l Gemüsebrühe', true));
    expect(fixOcrText('1 | Gemüsebrühe'), ('1 l Gemüsebrühe', true));
    expect(fixOcrText('11 Gemüsebrühe'), ('1 l Gemüsebrühe', true));
    expect(fixOcrText('11 Kartoffeln'), ('11 Kartoffeln', false));
    expect(fixOcrText('21 Kirschen'), ('21 Kirschen', false));
    expect(fixOcrText('200 mi Sahne'), ('200 ml Sahne', true));
    expect(fixOcrText('% TL Kümmel'), ('? TL Kümmel', true));
    expect(fixOcrText('½ TL Kümmel'), ('½ TL Kümmel', false));
    expect(fixOcrText('Lauch in Ringe schneiden'), ('Lauch in Ringe schneiden', false));
  });

  test('Echte Ausgabe einer schrägen Testseite', () {
    final l = classifyOcr([
      for (final (t, c) in [
        ('Omas Kartoffelsuppe', 91.0),
        ('Zutaten', 96.0),
        ('Für 4 Personen', 96.0),
        ('1 kg Kartoffeln', 91.0),
        ('2 Möhren', 96.0),
        ('1 Stange Lauch', 95.0),
        ('1 | Gemüsebrühe', 88.0),
        ('200 ml Sahne', 74.0),
        ('¥ TL Kümmel', 42.0),
        ('4 Wiener Würstchen', 93.0),
        ('Salz und Pfeffer', 93.0),
        ('Zubereitung', 92.0),
        ('1. Kartoffeln und Möhren schälen und würfeln, den', 93.0),
        ('Lauch in feine Ringe schneiden und gründlich waschen.', 93.0),
        ('2. Butter zerlassen, das Gemüse 5 Minuten andünsten.', 88.0),
        ('Mit der Brühe ablöschen und alles zugedeckt etwa', 95.0),
        ('20 Minuten weich kochen.', 95.0),
        ('3. Die Sahne zugeben, die Suppe fein pürieren und mit', 92.0),
        ('Salz, Pfeffer und Kümmel abschmecken. Würstchen', 94.0),
        ('in Scheiben schneiden und darin erwärmen.', 95.0),
      ])
        OcrLine(t, Rect.zero, c),
    ]);
    expect(
      [
        for (final x in l)
          if (x.unsure) x.text,
      ],
      ['1 l Gemüsebrühe', '200 ml Sahne', '? TL Kümmel'],
    );
    final d = draftFromLines(l);
    expect((d.name, d.servings, d.ingredients.length, d.steps.length), ('Omas Kartoffelsuppe', 4, 8, 3));
    expect(d.steps[1].text, endsWith('etwa 20 Minuten weich kochen.'));
    expect(d.ingredients[5].amount, isNull);
  });
}
