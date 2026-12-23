import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../data/kitchen.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Rezepte, die hier und auf dem Server verschieden geändert wurden: beide Fassungen
/// nebeneinander, du wählst, welche gilt.
class ConflictsPage extends StatelessWidget {
  const ConflictsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final kitchen = context.kitchen;
    return ListenableBuilder(
      listenable: kitchen,
      builder: (context, _) {
        final conflicts = kitchen.conflicts;
        return Scaffold(
          appBar: AppBar(title: Text(l.conflictsTitle)),
          body: conflicts.isEmpty
              ? EmptyState(icon: Icons.check_circle_outline, title: l.noConflicts)
              : Constrained(
                  maxWidth: 900,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(l.conflictsExplain, style: TextStyle(color: context.pal.muted)),
                      ),
                      for (final e in conflicts.entries) _ConflictCard(id: e.key, conflict: e.value),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.id, required this.conflict});

  final String id;
  final Conflict conflict;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final k = context.kitchen;
    final name = conflict.mine?.name ?? conflict.server?.name ?? '';
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final mine = _Side(title: l.versionMine, recipe: conflict.mine, other: conflict.server);
    final server = _Side(title: l.versionServer, recipe: conflict.server, other: conflict.mine);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            if (wide)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: mine),
                    const SizedBox(width: 12),
                    Expanded(child: server),
                  ],
                ),
              )
            else ...[
              mine,
              const SizedBox(height: 10),
              server,
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => k.resolve(id, keepMine: true),
                    child: Text(conflict.mine == null ? l.keepDeleted : l.keepMine, textAlign: TextAlign.center),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => k.resolve(id, keepMine: false),
                    child: Text(conflict.server == null ? l.takeDeleted : l.takeServer, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Eine Fassung in Kurzform; was sich von der anderen unterscheidet, ist markiert
class _Side extends StatelessWidget {
  const _Side({required this.title, required this.recipe, required this.other});

  final String title;
  final Recipe? recipe;
  final Recipe? other;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final r = recipe;
    final o = other;
    Widget line(String label, String value, bool differs) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(color: p.muted),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: differs ? FontWeight.w600 : FontWeight.w400,
                color: differs ? p.accentText : p.ink,
              ),
            ),
          ],
        ),
        style: t.bodySmall?.copyWith(fontSize: 12.5),
      ),
    );
    String ings(Recipe x) => x.ingredients.map((i) => i.food).join(', ');
    String steps(Recipe x) => x.steps.map((s) => s.text).join(' ');
    final changed = r == null || r.updatedAt == 0
        ? ''
        : DateFormat.yMd(
            Localizations.localeOf(context).toLanguageTag(),
          ).add_Hm().format(DateTime.fromMillisecondsSinceEpoch(r.updatedAt * 1000));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleSmall),
          if (r == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l.versionDeleted, style: TextStyle(color: p.accentText)),
            )
          else ...[
            if (changed.isNotEmpty) line(l.changedAt, changed, false),
            line(l.recipeName, r.name, o != null && o.name != r.name),
            line(l.servings, '${r.servings}', o != null && o.servings != r.servings),
            line(l.ingredients, '${r.ingredients.length} – ${ings(r)}', o != null && ings(o) != ings(r)),
            if (r.nutrition != null || o?.nutrition != null)
              line(l.nutrition, nutritionText(r.nutrition, l), o != null && o.nutrition != r.nutrition),
            line(l.preparation, l.stepsCount(r.steps.length), o != null && steps(o) != steps(r)),
            if (r.notes.isNotEmpty || (o?.notes.isNotEmpty ?? false))
              line(l.notes, r.notes.isEmpty ? '–' : r.notes, o != null && o.notes != r.notes),
          ],
        ],
      ),
    );
  }
}
