import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';

import '../core/scope.dart';
import '../core/share.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import 'import_sheet.dart';
import 'mealplan_page.dart';
import 'recipes_page.dart';
import 'settings_page.dart';
import 'shopping_page.dart';
import 'text_import_page.dart';

enum _Tab { recipes, plan, shopping, more }

/// Rahmen mit Reitern: unten auf dem Handy, links auf Tablet und im Browser.
/// Ist der Wochenplan abgeschaltet, fehlt nur sein Reiter.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  _Tab _tab = _Tab.recipes;

  @override
  void initState() {
    super.initState();
    ShareInbox.listen(onLinks: _shared, onText: _sharedText);
  }

  /// Links aus dem Teilen-Menü. Android öffnet die App direkt: Import mit Vorschau.
  /// iOS bringt eine Warteliste mit: alles nacheinander ohne Rückfrage übernehmen.
  void _shared(List<String> links) {
    if (!mounted || !context.canEdit) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _importQueue(links);
    } else if (links.isNotEmpty) {
      setState(() => _tab = _Tab.recipes);
      showImportSheet(context, initial: links.first, start: true);
    }
  }

  /// Geteilter Rezepttext (z. B. aus einer E-Mail): zum Prüfen öffnen
  void _sharedText(String text) {
    if (!mounted || !context.canEdit) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TextImportPage(initial: text)));
  }

  Future<void> _importQueue(List<String> links) async {
    final l = L.of(context);
    final r = await ShareQueue.run(
      context.kitchen,
      links,
      onStart: (count) {
        if (mounted) showMessage(context, l.shareImporting(count));
      },
    );
    if (r == null || !mounted) return;
    final lines = [
      if (r.imported > 0) l.shareImported(r.imported),
      for (final (link, e) in r.failed)
        if (!(e is ApiException && e.code == 'unreachable'))
          l.shareFailed(Uri.tryParse(link)?.host ?? link, errorText(context, e)),
      if (r.waiting > 0) l.shareWaiting(r.waiting),
    ];
    if (lines.isNotEmpty) showMessage(context, lines.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final plan = context.settings.mealplan;
    final tabs = [_Tab.recipes, if (plan) _Tab.plan, if (context.settings.shoppingTab) _Tab.shopping, _Tab.more];
    if (!tabs.contains(_tab)) _tab = _Tab.recipes;
    final index = tabs.indexOf(_tab);

    (IconData, IconData, String) info(_Tab t) => switch (t) {
      _Tab.recipes => (Icons.menu_book_outlined, Icons.menu_book, l.tabRecipes),
      _Tab.plan => (Icons.calendar_month_outlined, Icons.calendar_month, l.tabPlan),
      _Tab.shopping => (Icons.shopping_basket_outlined, Icons.shopping_basket, l.tabShopping),
      _Tab.more => (Icons.settings_outlined, Icons.settings, l.tabSettings),
    };

    final pages = IndexedStack(
      index: index,
      children: [
        for (final t in tabs)
          switch (t) {
            _Tab.recipes => const RecipesPage(),
            _Tab.plan => const MealPlanPage(),
            _Tab.shopping => const ShoppingPage(),
            _Tab.more => const SettingsPage(),
          },
      ],
    );

    final wide = MediaQuery.sizeOf(context).width >= 840;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _tab = tabs[i]),
              labelType: NavigationRailLabelType.all,
              leading: const Padding(padding: EdgeInsets.only(top: 18, bottom: 22), child: CMark(height: 44)),
              destinations: [
                for (final t in tabs)
                  NavigationRailDestination(
                    icon: Icon(info(t).$1),
                    selectedIcon: Icon(info(t).$2),
                    label: Text(info(t).$3),
                  ),
              ],
            ),
            VerticalDivider(width: 1, color: context.pal.line),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      body: pages,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.pal.line)),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => setState(() => _tab = tabs[i]),
          destinations: [
            for (final t in tabs)
              NavigationDestination(icon: Icon(info(t).$1), selectedIcon: Icon(info(t).$2), label: info(t).$3),
          ],
        ),
      ),
    );
  }
}
