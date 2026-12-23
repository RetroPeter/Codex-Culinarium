import 'package:flutter_test/flutter_test.dart';
import 'package:codex_culinarium/core/format.dart';
import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/data/shopping.dart';

void main() {
  test('Mengen lesbar und umgerechnet', () {
    expect(formatAmount(0.5, 'TL'), '½');
    expect(formatAmount(1.5, ''), '1½');
    expect(formatAmount(250, 'g'), '250');
    expect(formatAmount(1.25, 'kg'), '1,25');
    expect(amountText(const Ingredient(food: 'Mehl', amount: 250, unit: 'g'), 2), '500 g');
    expect(amountText(const Ingredient(food: 'Zwiebeln', amount: 1, amountMax: 2), 1), '1–2');
    expect(amountText(const Ingredient(food: 'Salz'), 3), '');
    expect(amountText(const Ingredient(food: 'Kürbis', amount: 1, unit: 'kg'), 0.5), '0,5 kg');
  });

  test('Mengen aus dem Editor', () {
    expect(parseAmount(''), (null, null));
    expect(parseAmount('2,5'), (2.5, null));
    expect(parseAmount('½'), (0.5, null));
    expect(parseAmount('1 1/2'), (1.5, null));
    expect(parseAmount('1-2'), (1.0, 2.0));
    expect(parseAmount('viel'), isNull);
  });

  test('Zeiten und Wochen', () {
    expect(formatMinutes(35), '35 Min.');
    expect(formatMinutes(80), '1 Std. 20 Min.');
    expect(formatClock(const Duration(minutes: 14, seconds: 32)), '14:32');
    expect(dayKey(weekStart(DateTime(2026, 12, 20))), '2026-12-14');
    expect(isoWeek(DateTime(2026, 12, 20)), 51);
    expect(isoWeek(DateTime(2027, 1, 1)), 53);
  });

  // Prüft die Zeitumstellung nur mit deutscher Zeitzone: TZ=Europe/Berlin flutter test
  test('Wochen über die Zeitumstellung', () {
    expect(isoWeek(DateTime(2026, 7, 20)), 30);
    expect(isoWeek(DateTime(2026, 6, 29)), 27);
    expect(dayKey(addDays(DateTime(2026, 10, 19), 7)), '2026-10-26');
    expect(dayKey(addDays(DateTime(2026, 3, 30), -7)), '2026-03-23');
    expect(dayKey(weekStart(DateTime(2026, 10, 25, 23, 30))), '2026-10-19');
  });

  test('Zutaten zusammenzählen', () {
    const soup = Recipe(
      id: '1',
      name: 'Suppe',
      ingredients: [
        Ingredient(food: 'Zwiebeln', amount: 2),
        Ingredient(food: 'Salz'),
      ],
    );
    const pie = Recipe(
      id: '2',
      name: 'Kuchen',
      ingredients: [
        Ingredient(food: 'zwiebeln', amount: 1),
        Ingredient(food: 'Salz', amount: 1),
        Ingredient(food: 'Salz', amount: 1),
      ],
    );
    final [onions, salt] = sumIngredients([(soup, 0.5), (pie, 1)]);
    expect((onions.$1, onions.$3, onions.$4.join('+')), ('Zwiebeln', 2.0, 'Suppe+Kuchen'));
    expect((salt.$1, salt.$3), ('Salz', null), reason: 'Ohne Menge bleibt die Summe offen');
  });

  test('Zutaten im Schritt finden', () {
    const ings = [Ingredient(food: 'rote Linsen'), Ingredient(food: 'Zwiebeln'), Ingredient(food: 'Salz')];
    final found = mentions('Die Linsen waschen und die Zwiebel schneiden.', ings);
    expect(found.map((f) => f.$3.food), ['rote Linsen', 'Zwiebeln']);
    expect('Die Linsen waschen'.substring(found.first.$1, found.first.$2), 'Linsen');
  });
}
