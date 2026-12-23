import 'package:codex_culinarium/core/models.dart' as m;
import 'package:codex_culinarium/core/send_recipe.dart';
import 'package:codex_culinarium/core/share.dart';
import 'package:codex_culinarium/data/recipe_text.dart';
import 'package:codex_culinarium/l10n/app_localizations_de.dart';
import 'package:codex_culinarium/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

const cake = m.Recipe(
  id: 'x',
  name: 'Apfelkuchen',
  servings: 12,
  servingsUnit: 'Stück',
  prepMinutes: 30,
  cookMinutes: 70,
  nutrition: m.Nutrition(kcal: 280, protein: 4.5, fat: 12, carbs: 38),
  sourceUrl: 'https://example.org/kuchen',
  notes: 'Schmeckt am zweiten Tag besser.',
  ingredients: [
    m.Ingredient(section: 'Teig', amount: 250, unit: 'g', food: 'Mehl'),
    m.Ingredient(section: 'Teig', amount: 0.5, unit: 'TL', food: 'Salz'),
    m.Ingredient(section: 'Belag', amount: 1, amountMax: 2, unit: 'kg', food: 'Äpfel', note: 'säuerlich'),
    m.Ingredient(section: 'Belag', food: 'Zimt'),
  ],
  steps: [m.Step('Mehl und Salz verkneten.'), m.Step('Mit Äpfeln belegen und 40 Minuten backen.', 2400)],
);

void main() {
  for (final l in [LDe(), LEn()]) {
    test('Verschickter Text lässt sich wieder einlesen (${l.localeName})', () {
      final text = recipeAsText(cake, l);
      final d = draftFromLines(splitRecipeText(text));
      expect(d.name, cake.name);
      expect((d.servings, d.servingsUnit), (12, 'Stück'));
      expect((d.prepMinutes, d.cookMinutes), (30, 70));
      expect(d.nutrition, cake.nutrition);
      expect(d.sourceUrl, cake.sourceUrl);
      expect(d.notes, cake.notes);
      String show(m.Ingredient i) => '${i.section}|${i.amount}|${i.amountMax}|${i.unit}|${i.food}|${i.note}';
      expect([for (final i in d.ingredients) show(i)], [for (final i in cake.ingredients) show(i)]);
      expect(
        [for (final s in d.steps) (s.text, s.timerSeconds)],
        [for (final s in cake.steps) (s.text, s.timerSeconds)],
      );
    });
  }

  test('Mengen werden umgerechnet', () {
    final t = recipeAsText(cake, LDe(), factor: 2);
    expect(t, contains('Zutaten (24 Stück)'));
    expect(t, contains('- 500 g Mehl'));
    expect(t, contains('- 2–4 kg Äpfel, säuerlich'));
  });

  test('Geteiltes: Link oder ganzes Rezept', () {
    final (links, recipes) = ShareInbox.sort(['Schau mal: https://a.de/r', recipeAsText(cake, LDe()), '  ']);
    expect(links, ['https://a.de/r']);
    expect(recipes.length, 1);
  });
}
