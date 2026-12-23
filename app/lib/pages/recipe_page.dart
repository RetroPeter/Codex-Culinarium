import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';
import '../core/models.dart' hide Step;
import '../core/models.dart' as m show Step;
import '../core/print_recipe.dart';
import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'cook_page.dart';
import 'editor_page.dart';
import 'mealplan_page.dart';
import 'send_sheet.dart';
import 'shopping_sheet.dart';

/// Rezept: großes Foto, Zutaten mit umrechenbaren Portionen, Zubereitung,
/// unten „Einkaufen“ und „Kochen“. Auf breiten Bildschirmen Zutaten und Schritte nebeneinander.
class RecipePage extends StatefulWidget {
  const RecipePage({super.key, required this.id, this.preview});

  final String id;

  /// Eintrag aus der Liste (unbenutzt; das Rezept liegt auf dem Gerät)
  final RecipeSummary? preview;

  @override
  State<RecipePage> createState() => _RecipePageState();
}

class _RecipePageState extends State<RecipePage> {
  double? _servings;
  bool _showSteps = false;

  Recipe? get _r => context.kitchen.recipe(widget.id);

  double get _factor => (_servings ?? _r!.servings) / _r!.servings;

  void _mark({bool? favorite, bool? want, int? rating}) =>
      context.kitchen.mark(widget.id, favorite: favorite, wantToCook: want, rating: rating);

  Future<void> _menu(String action) async {
    final r = _r!;
    final l = L.of(context);
    switch (action) {
      case 'edit':
        final changed = await Navigator.of(
          context,
        ).push<Recipe>(MaterialPageRoute(builder: (_) => EditorPage(recipe: r)));
        if (changed != null && mounted) setState(() => _servings = changed.servings);
      case 'plan':
        await addToPlanDialog(context, r, servings: _servings);
      case 'send':
        await showSendSheet(context, r, _factor);
      case 'print':
        try {
          await printRecipe(r, kitchen: context.kitchen, l: l, factor: _factor);
        } catch (e) {
          if (mounted) showError(context, e);
        }
      case 'cooked':
        context.kitchen.cooked(r.id);
        showMessage(context, l.markedCooked);
      case 'rate':
        final v = await showDialog<int>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(l.rate),
            children: [
              for (var i = 5; i >= 0; i--)
                SimpleDialogOption(onPressed: () => Navigator.pop(ctx, i), child: Text(i == 0 ? l.noRating : '★' * i)),
            ],
          ),
        );
        if (v != null) _mark(rating: v);
      case 'delete':
        if (!await confirm(
          context,
          title: l.deleteRecipeQ(r.name),
          text: l.deleteRecipeText,
          yes: l.delete,
          danger: true,
        )) {
          return;
        }
        if (!mounted) return;
        Navigator.of(context).pop();
        context.kitchen.delete(r.id);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: context.kitchen, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final l = L.of(context);
    final r = _r;
    final p = context.pal;
    if (r == null) {
      // Gelöscht (z. B. durch den Abgleich)
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(icon: Icons.delete_outline, title: l.recipeGone),
      );
    }
    _servings ??= r.servings;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final editor = context.canEdit;
    final menu = PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: _menu,
      itemBuilder: (_) => [
        if (editor) PopupMenuItem(value: 'edit', child: Text(l.edit)),
        if (context.settings.mealplan) PopupMenuItem(value: 'plan', child: Text(l.addToPlan)),
        PopupMenuItem(value: 'cooked', child: Text(l.markCooked)),
        PopupMenuItem(value: 'rate', child: Text(l.rate)),
        if (!wide) PopupMenuItem(value: 'send', child: Text(l.sendRecipeMenu)),
        PopupMenuItem(value: 'print', child: Text(l.printRecipe)),
        if (editor) PopupMenuItem(value: 'delete', child: Text(l.delete)),
      ],
    );

    final head = _Header(
      recipe: r,
      onFavorite: () => _mark(favorite: !r.favorite),
      onWant: () => _mark(want: !r.wantToCook),
      menu: menu,
    );
    final ingredients = _Ingredients(
      recipe: r,
      servings: _servings!,
      factor: _factor,
      onServings: (v) => setState(() => _servings = v),
    );
    final steps = _Steps(recipe: r, factor: _factor);
    final extras = _Extras(recipe: r);

    final st = context.settings;
    final shop = st.shoppingTab || st.goodsTarget.complete;
    final bottom = BottomAction(
      child: Row(
        children: [
          if (shop) ...[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => showShoppingSheet(context, r, _factor),
                icon: const Icon(Icons.shopping_basket_outlined, size: 18),
                label: Text(l.shop),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: Palette.navy),
              onPressed: r.steps.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CookPage(recipe: r, factor: _factor),
                      ),
                    ),
              child: Text(l.cook),
            ),
          ),
        ],
      ),
    );

    if (wide) {
      return Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: l.sendRecipe,
              icon: const Icon(Icons.ios_share, size: 22),
              onPressed: () => showSendSheet(context, r, _factor),
            ),
            menu,
          ],
        ),
        bottomNavigationBar: bottom,
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
          child: Constrained(
            maxWidth: 1200,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 380,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(height: 260, width: 380, child: PhotoGallery(recipe: r)),
                      ),
                      const SizedBox(height: 18),
                      ingredients,
                    ],
                  ),
                ),
                const SizedBox(width: 40),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TitleBlock(
                        recipe: r,
                        onFavorite: () => _mark(favorite: !r.favorite),
                        onWant: () => _mark(want: !r.wantToCook),
                      ),
                      const SizedBox(height: 20),
                      Text(l.preparation, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      steps,
                      if (r.nutrition != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: SizedBox(width: 360, child: _NutritionCard(r.nutrition!)),
                        ),
                      extras,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      bottomNavigationBar: bottom,
      body: CustomScrollView(
        slivers: [
          head,
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TitleBlock(recipe: r),
                  const SizedBox(height: 14),
                  _Switch(
                    left: l.ingredients,
                    right: l.preparation,
                    rightSelected: _showSteps,
                    onChanged: (v) => setState(() => _showSteps = v),
                  ),
                  const SizedBox(height: 12),
                  if (_showSteps)
                    steps
                  else ...[
                    ingredients,
                    if (r.nutrition != null)
                      Padding(padding: const EdgeInsets.only(top: 20), child: _NutritionCard(r.nutrition!)),
                  ],
                  extras,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Foto oben mit Zurück, Herz und Menü
class _Header extends StatelessWidget {
  const _Header({required this.recipe, required this.onFavorite, required this.onWant, required this.menu});

  final Recipe recipe;
  final VoidCallback onFavorite;
  final VoidCallback onWant;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget round(Widget child) => Padding(
      padding: const EdgeInsets.all(6),
      child: Material(color: p.card, shape: const CircleBorder(), child: child),
    );
    return SliverAppBar(
      expandedHeight: recipe.image == null ? 120 : 260,
      pinned: true,
      backgroundColor: p.bg,
      leading: round(const BackButton()),
      actions: [
        round(_WantButton(recipe: recipe, onPressed: onWant)),
        round(_FavoriteButton(recipe: recipe, onPressed: onFavorite)),
        round(menu),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: recipe.image == null ? ColoredBox(color: p.photo) : PhotoGallery(recipe: recipe),
      ),
    );
  }
}

/// Merken für „Will ich kochen“ (Lesezeichen wie in der Liste)
class _WantButton extends StatelessWidget {
  const _WantButton({required this.recipe, required this.onPressed});

  final Recipe recipe;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return IconButton(
      tooltip: recipe.wantToCook ? l.unmarkWant : l.markWant,
      isSelected: recipe.wantToCook,
      icon: Icon(recipe.wantToCook ? Icons.bookmark : Icons.bookmark_border, color: context.pal.accentText),
      onPressed: onPressed,
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.recipe, required this.onPressed});

  final Recipe recipe;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return IconButton(
      tooltip: recipe.favorite ? l.unmarkFavorite : l.markFavorite,
      isSelected: recipe.favorite,
      icon: Icon(recipe.favorite ? Icons.favorite : Icons.favorite_border, color: context.pal.accentText),
      onPressed: onPressed,
    );
  }
}

/// Titelbild und weitere Fotos zum Wischen; Antippen zeigt sie groß
class PhotoGallery extends StatefulWidget {
  const PhotoGallery({super.key, required this.recipe});

  final Recipe recipe;

  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final names = [?widget.recipe.image, ...widget.recipe.photos];
    if (names.isEmpty) return ColoredBox(color: context.pal.photo);
    final page = _page.clamp(0, names.length - 1);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView(
          onPageChanged: (i) => setState(() => _page = i),
          children: [
            for (final (i, n) in names.indexed)
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => _PhotoViewer(names: names, start: i),
                  ),
                ),
                child: RecipeImage(n, thumb: false, radius: 0),
              ),
          ],
        ),
        if (names.length > 1)
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: Semantics(
              label: L.of(context).photoOf(page + 1, names.length),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < names.length; i++)
                    Container(
                      width: i == page ? 18 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: i == page ? 0.95 : 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Fotos bildschirmfüllend, mit Zoom
class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.names, required this.start});

  final List<String> names;
  final int start;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
    body: PageView(
      controller: PageController(initialPage: start),
      children: [
        for (final n in names)
          InteractiveViewer(maxScale: 4, child: RecipeImage(n, thumb: false, radius: 0, fit: BoxFit.contain)),
      ],
    ),
  );
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.recipe, this.onFavorite, this.onWant});

  final Recipe recipe;
  final VoidCallback? onFavorite;
  final VoidCallback? onWant;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final meta = <(IconData, String)>[
      if (recipe.prepMinutes != null)
        (Icons.content_cut, '${l.prep} ${formatMinutes(recipe.prepMinutes!, min: l.minutesShort, hour: l.hoursShort)}'),
      if (recipe.cookMinutes != null)
        (
          Icons.local_fire_department_outlined,
          '${l.cookTime} ${formatMinutes(recipe.cookMinutes!, min: l.minutesShort, hour: l.hoursShort)}',
        ),
      if (recipe.category != null) (Icons.folder_outlined, recipe.category!),
      if (recipe.rating != null) (Icons.star_outline, '★' * recipe.rating!),
      if (recipe.cookedCount > 0) (Icons.check_circle_outline, l.cookedTimes(recipe.cookedCount)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(recipe.name, style: t.headlineSmall)),
            if (onWant != null) _WantButton(recipe: recipe, onPressed: onWant!),
            if (onFavorite != null) _FavoriteButton(recipe: recipe, onPressed: onFavorite!),
          ],
        ),
        if (recipe.description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(recipe.description, style: t.bodyMedium?.copyWith(color: p.muted)),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            if (recipe.nutrition?.kcal case final kcal?)
              Text(
                '${formatNumber(kcal, decimal: l.decimal)} kcal',
                style: t.bodySmall?.copyWith(color: p.ink, fontWeight: FontWeight.w600),
              ),
            for (final (icon, text) in meta)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: p.muted),
                  const SizedBox(width: 4),
                  Text(text, style: t.bodySmall),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Umschalter Zutaten | Zubereitung wie in Entwurf 1
class _Switch extends StatelessWidget {
  const _Switch({required this.left, required this.right, required this.rightSelected, required this.onChanged});

  final String left;
  final String right;
  final bool rightSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget part(String text, bool selected, bool value) => Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? p.button : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            text,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: selected ? p.onButton : p.muted),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [part(left, !rightSelected, false), part(right, rightSelected, true)]),
    );
  }
}

class _Ingredients extends StatelessWidget {
  const _Ingredients({required this.recipe, required this.servings, required this.factor, required this.onServings});

  final Recipe recipe;
  final double servings;
  final double factor;
  final ValueChanged<double> onServings;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final unit = recipe.servingsUnit.isEmpty ? l.servings : recipe.servingsUnit;
    // Schritte: ganze Portionen, unter 1 in halben
    final step = servings <= 1 ? 0.5 : 1.0;
    Widget round(IconData icon, VoidCallback? onTap) => InkResponse(
      onTap: onTap,
      radius: 22,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.card,
          border: Border.all(color: p.line),
        ),
        child: Icon(icon, size: 18, color: onTap == null ? p.line : p.ink),
      ),
    );
    final rows = <Widget>[];
    String? section;
    for (final i in recipe.ingredients) {
      if (i.section != section) {
        section = i.section;
        if (section.isNotEmpty) rows.add(SectionLabel(section));
      }
      rows.add(
        Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 86,
                child: Text(
                  amountText(i, factor, decimal: l.decimal),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: p.accentText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(child: Text(foodText(i))),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(unit, style: TextStyle(color: p.muted)),
            const Spacer(),
            round(Icons.remove, servings - step <= 0 ? null : () => onServings(servings - step)),
            SizedBox(
              width: 48,
              child: Text(
                formatNumber(servings, decimal: l.decimal),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            round(Icons.add, servings >= 200 ? null : () => onServings(servings + step)),
          ],
        ),
        const SizedBox(height: 6),
        if (recipe.ingredients.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(l.noIngredients, style: TextStyle(color: p.muted)),
          )
        else
          ...rows,
      ],
    );
  }
}

/// Nährwerte je Portion; fehlende Angaben entfallen
class _NutritionCard extends StatelessWidget {
  const _NutritionCard(this.nutrition);

  final Nutrition nutrition;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final n = nutrition;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(l.nutrition, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 18)),
                ),
                Text(l.perServing, style: TextStyle(fontSize: 13, color: p.muted)),
              ],
            ),
            const SizedBox(height: 10),
            for (final (label, value, unit) in [
              (l.energy, n.kcal, 'kcal'),
              (l.protein, n.protein, 'g'),
              (l.fat, n.fat, 'g'),
              (l.carbs, n.carbs, 'g'),
            ])
              if (value != null)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: p.line)),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      Text(
                        '${formatNumber(value, decimal: l.decimal)} $unit',
                        style: const TextStyle(fontWeight: FontWeight.w600),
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

/// Schritte mit Nummer; erwähnte Zutaten sind unterstrichen
class _Steps extends StatelessWidget {
  const _Steps({required this.recipe, required this.factor});

  final Recipe recipe;
  final double factor;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = L.of(context);
    if (recipe.steps.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(l.noSteps, style: TextStyle(color: p.muted)),
      );
    }
    return Column(
      children: [
        for (final (n, s) in recipe.steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${n + 1}',
                    style: TextStyle(
                      fontFamily: serif,
                      fontWeight: FontWeight.w600,
                      fontSize: 18,
                      color: p.accentText,
                      height: 1.2,
                    ),
                  ),
                ),
                Expanded(
                  child: StepText(step: s, ingredients: recipe.ingredients, factor: factor),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Text eines Schritts; Antippen einer markierten Zutat zeigt ihre Menge.
class StepText extends StatelessWidget {
  const StepText({super.key, required this.step, required this.ingredients, required this.factor, this.style});

  final m.Step step;
  final List<Ingredient> ingredients;
  final double factor;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = L.of(context);
    final base = style ?? Theme.of(context).textTheme.bodyLarge!;
    final spans = <InlineSpan>[];
    var pos = 0;
    for (final (start, end, ing) in mentions(step.text, ingredients)) {
      if (start > pos) spans.add(TextSpan(text: step.text.substring(pos, start)));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Tooltip(
            triggerMode: TooltipTriggerMode.tap,
            showDuration: const Duration(seconds: 3),
            message: '${amountText(ing, factor, decimal: l.decimal)} ${foodText(ing)}'.trim(),
            child: Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.accent, width: 2)),
              ),
              child: Text(step.text.substring(start, end), style: base),
            ),
          ),
        ),
      );
      pos = end;
    }
    if (pos < step.text.length) spans.add(TextSpan(text: step.text.substring(pos)));
    return Text.rich(TextSpan(style: base, children: spans));
  }
}

/// Notizen, Schlagwörter und Quelle
class _Extras extends StatelessWidget {
  const _Extras({required this.recipe});

  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final source = recipe.sourceUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (recipe.notes.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(l.notes, style: t.titleMedium),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
            child: Text(recipe.notes),
          ),
        ],
        if (recipe.tags.isNotEmpty) ...[
          const SizedBox(height: 18),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final tag in recipe.tags) Chip(label: Text(tag))]),
        ],
        if (source != null) ...[
          const SizedBox(height: 18),
          InkWell(
            onTap: () => launchUrl(Uri.parse(source), mode: LaunchMode.externalApplication),
            child: Row(
              children: [
                Icon(Icons.link, size: 16, color: p.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l.sourceFrom(recipe.sourceName ?? Uri.tryParse(source)?.host ?? source),
                    style: t.bodySmall?.copyWith(decoration: TextDecoration.underline),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (recipe.createdBy != null) ...[
          const SizedBox(height: 8),
          Text(l.addedBy(recipe.createdBy!), style: t.bodySmall),
        ],
      ],
    );
  }
}
