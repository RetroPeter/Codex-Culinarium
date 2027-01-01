import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'recipe_page.dart';

String mealName(L l, Meal m) => switch (m) {
  Meal.breakfast => l.mealBreakfast,
  Meal.lunch => l.mealLunch,
  Meal.dinner => l.mealDinner,
  Meal.snack => l.mealSnack,
};

/// Wochenplan des Haushalts: sieben Tage untereinander, je Tag Rezepte und Notizen.
class MealPlanPage extends StatefulWidget {
  const MealPlanPage({super.key});

  @override
  State<MealPlanPage> createState() => _MealPlanPageState();
}

class _MealPlanPageState extends State<MealPlanPage> {
  DateTime _week = weekStart(DateTime.now());

  void _shift(int weeks) => setState(() => _week = addDays(_week, 7 * weeks));

  Future<void> _add(DateTime day) => showAddToDaySheet(context, day);

  Future<void> _open(String recipeId) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipePage(id: recipeId)));

  Future<void> _entryMenu(PlanEntry e) async {
    final l = L.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (e.recipeId != null)
              ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(l.openRecipe),
                onTap: () => Navigator.pop(ctx, 'open'),
              ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(l.moveToDay),
              onTap: () => Navigator.pop(ctx, 'move'),
            ),
            if (e.recipeId != null)
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: Text(l.changeServings),
                onTap: () => Navigator.pop(ctx, 'servings'),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(l.removeFromPlan),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final kitchen = context.kitchen;
    switch (action) {
      case 'open':
        await _open(e.recipeId!);
      case 'move':
        final picked = await pickPlanDay(context, parseDay(e.day));
        if (picked != null) kitchen.updatePlan(e.id, day: dayKey(picked));
      case 'servings':
        final text = await askText(
          context,
          title: l.changeServings,
          initial: formatNumber(e.servings ?? kitchen.recipe(e.recipeId ?? '')?.servings ?? 4, decimal: l.decimal),
          ok: l.save,
        );
        final v = double.tryParse((text ?? '').replaceAll(',', '.'));
        if (v != null && v > 0) kitchen.updatePlan(e.id, servings: v);
      case 'delete':
        kitchen.removePlan(e.id);
    }
  }

  /// Freie Abende der Woche mit Rezepten füllen: zuerst „Will ich kochen“, dann Favoriten, dann der Rest
  Future<void> _autofill() async {
    final l = L.of(context);
    final kitchen = context.kitchen;
    final entries = kitchen.plan(dayKey(_week), dayKey(addDays(_week, 6)));
    final taken = {
      for (final e in entries)
        if (e.meal == Meal.dinner) e.day,
    };
    final used = {for (final e in entries) ?e.recipeId};
    final free = [
      for (var i = 0; i < 7; i++)
        if (!taken.contains(dayKey(addDays(_week, i)))) addDays(_week, i),
    ];
    if (free.isEmpty) {
      showMessage(context, l.weekFull);
      return;
    }
    final rnd = Random();
    List<Recipe> pool(bool Function(Recipe) f) =>
        (kitchen.recipes.where((r) => f(r) && !used.contains(r.id)).toList()..shuffle(rnd));
    final candidates = [
      ...pool((r) => r.wantToCook),
      ...pool((r) => r.favorite && !r.wantToCook),
      ...pool((r) => !r.favorite && !r.wantToCook),
    ];
    if (candidates.isEmpty) {
      showMessage(context, l.noRecipesYet);
      return;
    }
    if (!await confirm(
      context,
      title: l.autofillTitle,
      text: l.autofillText(min(free.length, candidates.length)),
      yes: l.autofill,
    )) {
      return;
    }
    for (final (i, day) in free.indexed) {
      if (i >= candidates.length) break;
      kitchen.addToPlan(day: dayKey(day), meal: Meal.dinner, recipeId: candidates[i].id);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: context.kitchen, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = dayKey(DateTime.now());
    final end = addDays(_week, 6);
    final all = context.kitchen.plan(dayKey(_week), dayKey(end));
    // Ohne Bearbeitungsrecht: Plan ansehen und Rezepte öffnen, aber nichts ändern
    final editor = context.canEdit;

    final Widget body;
    {
      body = RefreshIndicator(
        onRefresh: context.kitchen.sync,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
          children: [
            for (var i = 0; i < 7; i++)
              ...() {
                final day = addDays(_week, i);
                final key = dayKey(day);
                final entries = all.where((e) => e.day == key).toList();
                final isToday = key == today;
                return [
                  Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 6),
                    child: Row(
                      children: [
                        Text(
                          DateFormat('EEEE, d.', locale).format(day),
                          style: t.titleMedium?.copyWith(color: isToday ? p.accentText : p.ink),
                        ),
                        if (isToday) ...[const SizedBox(width: 8), Text(l.today, style: t.labelSmall)],
                      ],
                    ),
                  ),
                  for (final e in entries)
                    _EntryTile(
                      entry: e,
                      onTap: editor
                          ? () => _entryMenu(e)
                          : e.recipeId == null
                          ? null
                          : () => _open(e.recipeId!),
                    ),
                  if (editor) _AddTile(onTap: () => _add(day)),
                ];
              }(),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.tabPlan),
        actions: [
          IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left), tooltip: l.previousWeek),
          TextButton(
            onPressed: () => setState(() => _week = weekStart(DateTime.now())),
            child: Text(l.weekShort(isoWeek(_week))),
          ),
          IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right), tooltip: l.nextWeekTip),
          if (editor)
            IconButton(onPressed: _autofill, icon: const Icon(Icons.auto_awesome_outlined), tooltip: l.autofill),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(left: 18, bottom: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${DateFormat('d. MMMM', locale).format(_week)} – ${DateFormat('d. MMMM', locale).format(end)}',
                style: t.bodySmall,
              ),
            ),
          ),
        ),
      ),
      body: Constrained(maxWidth: 760, child: body),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap});

  final PlanEntry entry;

  /// null = nicht antippbar (Notiz ohne Bearbeitungsrecht)
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = L.of(context);
    final t = Theme.of(context).textTheme;
    final recipe = entry.recipeId == null ? null : context.kitchen.recipe(entry.recipeId!);
    final isNote = recipe == null;
    final servings = entry.servings ?? recipe?.servings;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isNote ? p.soft : p.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: isNote ? null : Border.all(color: p.line),
            ),
            child: Row(
              children: [
                if (isNote)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.sticky_note_2_outlined, color: p.muted, size: 22),
                  )
                else
                  RecipeImage(recipe.image, width: 44, height: 44, radius: 10),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mealName(l, entry.meal), style: t.bodySmall),
                      Text(isNote ? entry.note : recipe.name, style: t.titleSmall),
                    ],
                  ),
                ),
                if (!isNote && servings != null)
                  Text('${formatNumber(servings, decimal: l.decimal)} ${l.servingsShort}', style: t.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.line, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add, size: 16, color: p.muted),
            const SizedBox(width: 6),
            Text(L.of(context).addRecipeOrNote, style: TextStyle(color: p.muted, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

/// Rezept oder Notiz für einen Tag wählen
Future<void> showAddToDaySheet(BuildContext context, DateTime day) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _AddToDay(day: day),
);

class _AddToDay extends StatefulWidget {
  const _AddToDay({required this.day});

  final DateTime day;

  @override
  State<_AddToDay> createState() => _AddToDayState();
}

class _AddToDayState extends State<_AddToDay> {
  final _query = TextEditingController();
  Meal _meal = Meal.dinner;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _save({String? recipeId, String? note}) {
    context.kitchen.addToPlan(day: dayKey(widget.day), meal: _meal, recipeId: recipeId, note: note ?? '');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final q = _query.text.toLowerCase();
    final recipes = [
      for (final r in context.kitchen.recipes)
        if (q.isEmpty || r.name.toLowerCase().contains(q)) r,
    ]..sort((a, b) => (b.wantToCook ? 1 : 0).compareTo(a.wantToCook ? 1 : 0));
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEEE, d. MMMM', locale).format(widget.day),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final m in Meal.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(mealName(l, m)),
                              selected: _meal == m,
                              onSelected: (_) => setState(() => _meal = m),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _query,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: l.searchRecipe,
                      prefixIcon: Icon(Icons.search, color: p.muted, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: Text(l.addNote),
              subtitle: Text(l.addNoteHint),
              onTap: () async {
                final note = await askText(
                  context,
                  title: l.addNote,
                  hint: l.addNoteHint,
                  maxLength: maxPlanNoteLength,
                  ok: l.save,
                );
                if (note != null) _save(note: note);
              },
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  for (final r in recipes)
                    ListTile(
                      leading: RecipeImage(r.image, width: 44, height: 44, radius: 10),
                      title: Text(r.name),
                      subtitle: r.wantToCook ? Text(l.filterWant) : null,
                      onTap: () => _save(recipeId: r.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kalender für den Wochenplan: ein Jahr zurück bis zwei Jahre voraus
Future<DateTime?> pickPlanDay(BuildContext context, DateTime initial) {
  final now = DateTime.now();
  final first = DateTime(now.year - 1, now.month, now.day);
  final last = DateTime(now.year + 2, now.month, now.day);
  return showDatePicker(
    context: context,
    initialDate: initial.isBefore(first) ? first : (initial.isAfter(last) ? last : initial),
    firstDate: first,
    lastDate: last,
  );
}

/// Aus dem Rezept heraus: Tag und Mahlzeit wählen
Future<void> addToPlanDialog(BuildContext context, Recipe r, {double? servings}) async {
  final l = L.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final today = DateTime.now();
  var meal = Meal.dinner;
  final day = await showModalBottomSheet<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(l.addToPlan, style: Theme.of(ctx).textTheme.headlineSmall),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  for (final m in Meal.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(mealName(l, m)),
                        selected: meal == m,
                        onSelected: (_) => set(() => meal = m),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 300,
              child: ListView(
                children: [
                  for (var i = 0; i < 14; i++)
                    ListTile(
                      dense: true,
                      title: Text(DateFormat('EEEE, d. MMMM', locale).format(addDays(today, i))),
                      trailing: i == 0 ? Text(l.today, style: Theme.of(ctx).textTheme.labelSmall) : null,
                      onTap: () => Navigator.pop(ctx, addDays(today, i)),
                    ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: Text(l.otherDate),
                    onTap: () async {
                      final picked = await pickPlanDay(ctx, addDays(today, 14));
                      if (picked != null && ctx.mounted) Navigator.pop(ctx, picked);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (day == null || !context.mounted) return;
  context.kitchen.addToPlan(
    day: dayKey(day),
    meal: meal,
    recipeId: r.id,
    servings: servings != null && servings != r.servings ? servings : null,
  );
  showMessage(context, l.addedToPlan(DateFormat('EEEE', locale).format(day)));
}
