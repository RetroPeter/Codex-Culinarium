import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../data/kitchen.dart';
import '../l10n/app_localizations.dart';
import '../widgets/common.dart';
import 'shopping_sheet.dart';

enum _Source { thisWeek, nextWeek, want }

/// Einkauf-Reiter: Zutaten der geplanten Woche oder aller „Will ich kochen“-Rezepte,
/// zusammengezählt und zum Abhaken. Ohne Wochenplan gibt es nur „Will ich kochen“.
class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  _Source? _source;
  List<ShopItem>? _items;
  String _subtitle = '';
  Object? _error;
  bool _loading = false;
  int _generation = 0;
  String? _signature;

  /// Haken der einfachen Einkaufsliste: je Woche bzw. „Will ich kochen“
  String _scope = '';

  Kitchen? _kitchen;

  @override
  void dispose() {
    _kitchen?.removeListener(_changed);
    super.dispose();
  }

  /// Plan oder Rezepte geändert (auch durch den Abgleich): neu zusammenzählen
  void _changed() {
    if (mounted) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_kitchen == null) {
      _kitchen = context.kitchen;
      _kitchen!.addListener(_changed);
    }
    final wanted = context.settings.mealplan ? _Source.thisWeek : _Source.want;
    if (_source == null || (!context.settings.mealplan && _source != _Source.want)) {
      _source = wanted;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    final l = L.of(context);
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<ShopItem> items;
      final String subtitle;
      if (_source == _Source.want) {
        final recipes = [
          for (final r in context.kitchen.recipes)
            if (r.wantToCook) r,
        ];
        items = _sum(recipes, l.decimal);
        subtitle = l.recipesCount(recipes.length);
        _scope = 'want';
        // Haken von Zutaten, deren Rezept nicht mehr vorgemerkt ist, fallen weg
        final keys = {for (final i in items) i.key};
        final kept = context.settings.bought(_scope).where(keys.contains).toSet();
        await context.settings.setBought(_scope, kept);
      } else {
        final start = weekStart(DateTime.now()).add(Duration(days: _source == _Source.nextWeek ? 7 : 0));
        final end = start.add(const Duration(days: 6));
        final needed = context.kitchen.planIngredients(dayKey(start), dayKey(end));
        items = [
          for (final (food, unit, amount, recipes) in needed)
            ShopItem(food, shopAmount(amount, unit, l.decimal), unit: unit, detail: recipes.join(', ')),
        ];
        subtitle = l.weekRange(isoWeek(start), _short(start, l), _short(end, l));
        _scope = 'w:${dayKey(start)}';
      }
      if (!mounted || gen != _generation) return;
      // Gleicher Inhalt (z. B. nach einem Abgleich ohne Änderung): Häkchen bleiben stehen
      final sig = [for (final i in items) '${i.food}|${i.amount}'].join(';');
      if (sig == _signature && _items != null) {
        _generation--;
        setState(() {
          _subtitle = subtitle;
          _loading = false;
        });
        return;
      }
      _signature = sig;
      setState(() {
        _items = items;
        _subtitle = subtitle;
      });
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  String _short(DateTime d, L l) => '${d.day}.${d.month}.';

  /// Gleiche Zutat mit gleicher Einheit zusammenzählen
  List<ShopItem> _sum(List<Recipe> recipes, String decimal) {
    final rows = <(String, String), (double?, Set<String>, bool)>{};
    for (final r in recipes) {
      for (final i in r.ingredients) {
        final key = (i.food.toLowerCase(), i.unit);
        final old = rows[key];
        final amount = switch ((old, i.amount)) {
          (null, final a) => a,
          ((final o, _, final unknown), final a) => unknown || o == null || a == null ? null : o + a,
        };
        rows[key] = (amount, {...?old?.$2, r.name}, (old?.$3 ?? false) || i.amount == null);
      }
    }
    final names = {
      for (final r in recipes)
        for (final i in r.ingredients) (i.food.toLowerCase(), i.unit): i.food,
    };
    return [
      for (final e in rows.entries)
        ShopItem(
          names[e.key]!,
          unit: e.key.$2,
          e.value.$1 == null ? e.key.$2 : '${formatAmount(e.value.$1!, e.key.$2, decimal: decimal)} ${e.key.$2}'.trim(),
          detail: e.value.$2.join(', '),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final t = Theme.of(context).textTheme;
    final plan = context.settings.mealplan;
    final header = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (s, label) in [
                  if (plan) (_Source.thisWeek, l.thisWeek),
                  if (plan) (_Source.nextWeek, l.nextWeek),
                  (_Source.want, l.filterWant),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _source == s,
                      onSelected: (_) {
                        setState(() => _source = s);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(_subtitle, style: t.bodySmall),
        ],
      ),
    );

    final Widget body;
    if (_loading && _items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = EmptyState(
        icon: Icons.cloud_off_outlined,
        title: l.loadFailed,
        text: errorText(context, _error!),
        action: FilledButton(onPressed: _load, child: Text(l.retry)),
      );
    } else if (_items == null || _items!.isEmpty) {
      body = ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        children: [
          header,
          const SizedBox(height: 40),
          EmptyState(
            icon: Icons.shopping_basket_outlined,
            title: l.nothingToBuy,
            text: _source == _Source.want ? l.nothingToBuyWant : l.nothingToBuyPlan,
          ),
        ],
      );
    } else {
      final settings = context.settings;
      final thisWeek = 'w:${dayKey(weekStart(DateTime.now()))}';
      body = ShoppingList(
        key: ValueKey('$_generation$_scope'),
        title: l.tabShopping,
        items: _items!,
        header: header,
        bought: settings.bought(_scope),
        // Vergangene Wochen werden dabei vergessen
        onBought: (keys) => settings.setBought(_scope, keys, keep: (s) => s == 'want' || s.compareTo(thisWeek) >= 0),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.tabShopping),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: l.reload)],
      ),
      body: Constrained(maxWidth: 760, child: body),
    );
  }
}
