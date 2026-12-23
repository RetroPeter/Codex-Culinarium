import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/ocr.dart';
import '../core/scope.dart';
import '../data/kitchen.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import 'editor_page.dart';
import 'import_sheet.dart';
import 'conflicts_page.dart';
import 'photo_import_page.dart';
import 'recipe_page.dart';
import 'text_import_page.dart';

enum _Filter { all, favorites, want }

/// Startseite: Rezepte als Liste nach Kategorien oder als Fotoraster, mit Suche und Filtern.
class RecipesPage extends StatefulWidget {
  const RecipesPage({super.key});

  @override
  State<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends State<RecipesPage> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;
  String? _tag;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Treffer der Suche (auch Zutaten); null = keine Suche aktiv
  Set<String>? get _hits => _search.text.trim().isEmpty ? null : context.kitchen.search(_search.text);

  List<RecipeSummary> _visible(List<RecipeSummary> all) {
    final hits = _hits;
    return [
      for (final r in all)
        if ((hits == null || hits.contains(r.id)) &&
            (_tag == null || r.tags.contains(_tag)) &&
            switch (_filter) {
              _Filter.all => true,
              _Filter.favorites => r.favorite,
              _Filter.want => r.wantToCook,
            })
          r,
    ];
  }

  Future<void> _open(RecipeSummary r) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => RecipePage(id: r.id, preview: r),
    ),
  );

  Future<void> _add() async {
    final l = L.of(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(l.newRecipe),
              subtitle: Text(l.newRecipeHint),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(l.importFromLink),
              subtitle: Text(l.importFromLinkHint),
              onTap: () => Navigator.pop(ctx, 'link'),
            ),
            if (Ocr.available)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(l.importFromPhoto),
                subtitle: Text(l.importFromPhotoHint),
                onTap: () => Navigator.pop(ctx, 'photo'),
              ),
            ListTile(
              leading: const Icon(Icons.notes),
              title: Text(l.importFromText),
              subtitle: Text(l.importFromTextHint),
              onTap: () => Navigator.pop(ctx, 'text'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'link') return showImportSheet(context);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (choice) {
          'photo' => const PhotoImportPage(),
          'text' => const TextImportPage(),
          _ => const EditorPage(),
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final kitchen = context.kitchen;
    final settings = context.settings;
    final p = context.pal;
    final editor = context.canEdit;

    return ListenableBuilder(
      listenable: kitchen,
      builder: (context, _) {
        final all = kitchen.recipes;
        final items = _visible(all);
        final wide = MediaQuery.sizeOf(context).width >= 840;
        final conflicts = kitchen.conflicts.length;
        final Widget body;
        if (all.isEmpty && kitchen.syncState == SyncState.running) {
          body = const Center(child: CircularProgressIndicator());
        } else if (all.isEmpty) {
          body = EmptyState(
            icon: Icons.menu_book_outlined,
            title: l.noRecipesYet,
            text: editor ? l.noRecipesYetHint : null,
            action: editor
                ? FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: Text(l.addRecipe))
                : null,
          );
        } else if (items.isEmpty) {
          body = EmptyState(icon: Icons.search_off, title: l.nothingFound);
        } else if (settings.listMode == ListMode.grid) {
          body = _Grid(items: items, onOpen: _open);
        } else {
          body = _GroupedList(items: items, onOpen: _open, grouped: _search.text.trim().isEmpty);
        }

        return Scaffold(
          floatingActionButton: editor
              ? FloatingActionButton(onPressed: _add, tooltip: l.addRecipe, child: const Icon(Icons.add, size: 28))
              : null,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              // Die Liste scrollt innerhalb der Seite (Tiefe 1); ohne Server gibt es nichts abzugleichen.
              notificationPredicate: (n) =>
                  n.depth <= 1 && n.metrics.axis == Axis.vertical && kitchen.syncState != SyncState.off,
              onRefresh: () => Future.wait([kitchen.sync(), settings.refresh()]),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Constrained(
                      maxWidth: 1100,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 10, 6),
                        child: Row(
                          children: [
                            if (wide)
                              Text(l.tabRecipes, style: Theme.of(context).textTheme.headlineMedium)
                            else
                              const Wordmark(size: 24),
                            const Spacer(),
                            const SyncButton(),
                            IconButton(
                              tooltip: settings.listMode == ListMode.list ? l.showGrid : l.showList,
                              onPressed: () => settings.setListMode(
                                settings.listMode == ListMode.list ? ListMode.grid : ListMode.list,
                              ),
                              icon: Icon(
                                settings.listMode == ListMode.list
                                    ? Icons.grid_view_outlined
                                    : Icons.view_list_outlined,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Constrained(
                      maxWidth: 1100,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (conflicts > 0)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Material(
                                  color: p.accent.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(12),
                                  child: ListTile(
                                    leading: Icon(Icons.call_split, color: p.accentText),
                                    title: Text(l.conflictsBanner(conflicts)),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => Navigator.of(
                                      context,
                                    ).push(MaterialPageRoute(builder: (_) => const ConflictsPage())),
                                  ),
                                ),
                              ),
                            TextField(
                              controller: _search,
                              onChanged: (_) => setState(() {}),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText: l.searchHint,
                                prefixIcon: Icon(Icons.search, color: p.muted, size: 20),
                                suffixIcon: _search.text.isEmpty
                                    ? null
                                    : IconButton(
                                        icon: const Icon(Icons.close, size: 18),
                                        onPressed: () => setState(_search.clear),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final (f, label) in [
                                    (_Filter.all, l.filterAll),
                                    (_Filter.favorites, l.filterFavorites),
                                    (_Filter.want, l.filterWant),
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(label),
                                        selected: _filter == f,
                                        onSelected: (_) => setState(() => _filter = f),
                                      ),
                                    ),
                                  if (_tag != null)
                                    InputChip(label: Text('#$_tag'), onDeleted: () => setState(() => _tag = null))
                                  else
                                    _TagPicker(onPick: (t) => setState(() => _tag = t)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverFillRemaining(hasScrollBody: true, child: body),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Knopf „Schlagwort“ mit Auswahl aus allen vorhandenen
class _TagPicker extends StatelessWidget {
  const _TagPicker({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final tags = [for (final (t, _) in context.kitchen.tags) t];
    if (tags.isEmpty) return const SizedBox.shrink();
    return ActionChip(
      avatar: const Icon(Icons.sell_outlined, size: 16),
      label: Text(L.of(context).tags),
      onPressed: () async {
        final t = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final t in tags) ActionChip(label: Text(t), onPressed: () => Navigator.pop(ctx, t))],
                ),
              ),
            ),
          ),
        );
        if (t != null) onPick(t);
      },
    );
  }
}

String metaLine(BuildContext context, RecipeSummary r) {
  final l = L.of(context);
  final parts = <String>[
    if (r.totalMinutes != null) formatMinutes(r.totalMinutes!, min: l.minutesShort, hour: l.hoursShort),
    '${formatNumber(r.servings, decimal: l.decimal)} ${r.servingsUnit.isEmpty ? l.servingsShort : r.servingsUnit}',
  ];
  return parts.join(' · ');
}

/// Liste mit kleinen Fotos, nach Kategorien in deren Reihenfolge gegliedert
class _GroupedList extends StatelessWidget {
  const _GroupedList({required this.items, required this.onOpen, required this.grouped});

  final List<RecipeSummary> items;
  final ValueChanged<RecipeSummary> onOpen;
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final children = <Widget>[];
    if (grouped) {
      final order = context.kitchen.categories;
      final byCat = <String?, List<RecipeSummary>>{};
      for (final r in items) {
        byCat.putIfAbsent(order.contains(r.category) ? r.category : null, () => []).add(r);
      }
      for (final name in [...order, null]) {
        final list = byCat[name];
        if (list == null) continue;
        children.add(SectionLabel(name ?? l.uncategorized));
        children.addAll(list.map((r) => _Row(r: r, onTap: () => onOpen(r))));
      }
    } else {
      children.addAll(items.map((r) => _Row(r: r, onTap: () => onOpen(r))));
    }
    return Constrained(
      maxWidth: 1100,
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 96), children: children),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.r, required this.onTap});

  final RecipeSummary r;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Row(
          children: [
            RecipeImage(r.image, width: 54, height: 54, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.name,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(metaLine(context, r), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (r.wantToCook) Icon(Icons.bookmark, size: 16, color: p.accentText),
            if (r.favorite) Icon(Icons.favorite, size: 16, color: p.accentText),
            Icon(Icons.chevron_right, color: p.muted),
          ],
        ),
      ),
    );
  }
}

/// Fotoraster wie eine Kartei
class _Grid extends StatelessWidget {
  const _Grid({required this.items, required this.onOpen});

  final List<RecipeSummary> items;
  final ValueChanged<RecipeSummary> onOpen;

  @override
  Widget build(BuildContext context) => Constrained(
    maxWidth: 1100,
    child: GridView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 230,
        mainAxisSpacing: 16,
        crossAxisSpacing: 14,
        childAspectRatio: 0.78,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final r = items[i];
        final p = context.pal;
        // Der Titel belegt immer zwei Zeilen, damit alle Fotos gleich hoch sind
        final title = Theme.of(context).textTheme.titleSmall!;
        final titleHeight = MediaQuery.textScalerOf(context).scale(title.fontSize!) * (title.height ?? 1.2) * 2;
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onOpen(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RecipeImage(r.image, thumb: true),
                    if (r.favorite)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: p.card,
                          child: Icon(Icons.favorite, size: 15, color: p.accentText),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: titleHeight,
                child: Text(r.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: title),
              ),
              Text(metaLine(context, r), style: Theme.of(context).textTheme.bodySmall, maxLines: 1),
            ],
          ),
        );
      },
    ),
  );
}

/// Wolke oben: Stand des Abgleichs; Antippen gleicht sofort ab. Ohne Server unsichtbar.
/// Symbol und Farbe des Abgleichs: grün verbunden, marineblau läuft, grau nicht erreichbar, rot Fehler
(IconData, Color) syncLook(SyncState state, Palette p) => switch (state) {
  SyncState.idle => (Icons.cloud_done_outlined, p.ok),
  SyncState.running => (Icons.cloud_sync_outlined, p.ink),
  SyncState.offline || SyncState.off => (Icons.cloud_off_outlined, p.muted),
  SyncState.error => (Icons.cloud_off_outlined, p.accentText),
};

class SyncButton extends StatelessWidget {
  const SyncButton({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final l = L.of(context);
    final p = context.pal;
    return ListenableBuilder(
      listenable: k,
      builder: (context, _) {
        final (icon, color) = syncLook(k.syncState, p);
        final tip = switch (k.syncState) {
          SyncState.off => '',
          SyncState.running => l.syncRunning,
          SyncState.idle => l.syncDone,
          SyncState.offline => l.syncOffline,
          SyncState.error => l.syncError(k.lastError ?? ''),
        };
        if (k.syncState == SyncState.off) return const SizedBox.shrink();
        return IconButton(
          tooltip: tip,
          icon: Icon(icon, color: color),
          onPressed: () async {
            await k.sync();
            if (context.mounted) {
              showMessage(context, switch (k.syncState) {
                SyncState.idle => l.syncDone,
                SyncState.offline => l.syncOffline,
                _ => l.syncError(k.lastError ?? ''),
              });
            }
          },
        );
      },
    );
  }
}
