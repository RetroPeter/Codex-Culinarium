import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/data/recipe_parser.dart';
import 'package:codex_culinarium/data/recipe_text.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> of(List<TextLine> l, LineKind k) => [
  for (final x in l)
    if (x.kind == k) x.text,
];

void main() {
  test('Text aus einem Messenger', () {
    final l = splitRecipeText('''
[12.03.26, 18:22] Oma: *Omas Kartoffelsuppe* (4 Portionen)

- 1 kg Kartoffeln
- 2 Möhren
- 1 Stange Lauch
- 200 ml Sahne
- Salz und Pfeffer

Kartoffeln und Möhren schälen und würfeln, den Lauch in Ringe schneiden.
Alles in der Brühe 20 Minuten weich kochen.

Guten Appetit, bis Sonntag!''');
    expect(of(l, LineKind.title), ['Omas Kartoffelsuppe']);
    expect(of(l, LineKind.servings), ['4 Portionen']);
    expect(of(l, LineKind.ingredient), [
      '1 kg Kartoffeln',
      '2 Möhren',
      '1 Stange Lauch',
      '200 ml Sahne',
      'Salz und Pfeffer',
    ]);
    expect(of(l, LineKind.step).length, 2);
    expect(of(l, LineKind.skip), ['Guten Appetit, bis Sonntag!']);
    final d = draftFromLines(l);
    expect(d.servings, 4);
    expect(d.ingredients.first.unit, 'kg');
    expect(d.steps[1].timerSeconds, 1200);
  });

  test('Kochbuch mit Überschriften, Gruppen, Umbrüchen und Nährwerten', () {
    final l = splitRecipeText('''
Apfelkuchen vom Blech
Zutaten für 12 Stück
Für den Teig:
250 g Mehl
125 g Butter (weich,
in Stücken)
1 Prise Salz
Für den Belag:
1 kg Äpfel
Zimt
Zubereitungszeit: 30 Min.
Backzeit: 1 Std. 10 Min.
Zubereitung
1. Mehl, Butter und Salz verkneten, dann kalt stel-
len und eine Stunde ruhen lassen.
2. 3 Äpfel schälen, in Spalten schnei-
den und auf den Teig legen. Bei 180 °C backen.
Pro Stück ca. 280 kcal, 4 g E, 12 g F, 38 g KH''');
    final d = draftFromLines(l);
    expect(d.name, 'Apfelkuchen vom Blech');
    expect((d.servings, d.servingsUnit), (12, 'Stück'));
    expect(
      [for (final i in d.ingredients) '${i.section}|${i.food}'],
      ['Für den Teig|Mehl', 'Für den Teig|Butter', 'Für den Teig|Salz', 'Für den Belag|Äpfel', 'Für den Belag|Zimt'],
    );
    expect(d.steps.length, 2);
    expect(d.steps[0].text, 'Mehl, Butter und Salz verkneten, dann kalt stellen und eine Stunde ruhen lassen.');
    expect(d.steps[1].text, '3 Äpfel schälen, in Spalten schneiden und auf den Teig legen. Bei 180 °C backen.');
    expect(d.cookMinutes, 70);
    expect(d.nutrition, const Nutrition(kcal: 280, protein: 4, fat: 12, carbs: 38));
  });

  test('Mengen und Zutaten in zwei Spalten', () {
    final d = draftFromLines(
      splitRecipeText('Pfannkuchen\n250 g\nMehl\n3\nEier\n500 ml\nMilch\n\nAlles verrühren und ausbacken.'),
    );
    expect(
      [for (final i in d.ingredients) '${i.amount} ${i.unit} ${i.food}'],
      ['250.0 g Mehl', '3.0  Eier', '500.0 ml Milch'],
    );
    expect(d.steps.single.text, 'Alles verrühren und ausbacken.');
  });

  test('Englischer Text', () {
    final d = draftFromLines(
      splitRecipeText('''
Pancakes
Serves 4
Prep time: 10 minutes
Cook time: 15 minutes
Ingredients
2 cups flour
1 tsp salt
2 eggs
butter for frying
Method
Whisk everything together.
Fry until golden.
Enjoy!'''),
    );
    expect((d.name, d.servings, d.prepMinutes, d.cookMinutes), ('Pancakes', 4, 10, 15));
    expect(d.ingredients.length, 4);
    expect(d.steps.length, 2);
  });

  test('Ein einziger langer Absatz wird satzweise geteilt', () {
    final d = draftFromLines(
      splitRecipeText(
        '''
Suppe
1 kg Kartoffeln
2 Möhren

Kartoffeln und Möhren schälen und in grobe Würfel schneiden. Alles in der Brühe ca. 20 Min. Weich kochen lassen, dabei gelegentlich umrühren. Die Sahne zugeben, fein pürieren und die Würstchen darin langsam erwärmen.''',
      ),
    );
    expect(d.steps.length, 3);
    expect(d.steps[1].text, contains('ca. 20 Min. Weich'));
  });

  test('Zutaten mit Nährstoffnamen bleiben Zutaten', () {
    final d = draftFromLines(splitRecipeText('Test\n20 g Fett\n3 Eiweiß\n100 g Mehl\n\nAlles gut verrühren.'));
    expect(d.ingredients.length, 3);
    expect(d.nutrition, isNull);
  });

  test('Link mit Grußzeile ist kein Rezept', () {
    expect(looksLikeRecipe('Schau mal, das Rezept klingt gut:\nhttps://www.chefkoch.de/rezepte/1/x.html'), isFalse);
    expect(looksLikeRecipe('Suppe\n1 kg Kartoffeln\n2 Möhren\nAlles kochen und pürieren.'), isTrue);
  });

  test('Nährwerte aus einer Rezeptseite', () {
    Nutrition? n(String json) => parsePage(
      '<script type="application/ld+json">{"@type":"Recipe","name":"X","nutrition":$json}</script>',
      Uri.parse('https://a.de/r'),
    )!.draft.nutrition;
    expect(
      n('{"calories":"415 kcal","proteinContent":"18,5 g","fatContent":"19g","carbohydrateContent":39}'),
      const Nutrition(kcal: 415, protein: 18.5, fat: 19, carbs: 39),
    );
    expect(n('{"calories":"1736 kJ (415 kcal)"}')?.kcal, 415);
    expect(n('{"calories":"1736 kJ"}')?.kcal, 415);
    expect(n('{"calories":"1.234 kcal"}')?.kcal, 1234);
    expect(n('{"calories":"0 kcal"}'), isNull);
    expect(n('{"servingSize":"100 g","calories":"120 kcal"}'), isNull);
  });
}
