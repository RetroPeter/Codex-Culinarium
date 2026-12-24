import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/format.dart';
import '../core/models.dart' hide Step;
import '../core/models.dart' as m show Step;
import '../core/scope.dart';
import '../data/recipe_parser.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Eine Zeile im Zutaten-Editor: Gruppenüberschrift oder Zutat
class _Row {
  _Row.section(String name)
    : isSection = true,
      food = TextEditingController(text: name),
      amount = TextEditingController(),
      unit = TextEditingController(),
      note = TextEditingController();
  _Row.ingredient({String amount = '', String unit = '', String food = '', String note = ''})
    : isSection = false,
      amount = TextEditingController(text: amount),
      unit = TextEditingController(text: unit),
      food = TextEditingController(text: food),
      note = TextEditingController(text: note);

  final bool isSection;
  final TextEditingController amount;
  final TextEditingController unit;

  /// Zutat bzw. Name der Gruppe
  final TextEditingController food;
  final TextEditingController note;
  final key = UniqueKey();

  void dispose() {
    for (final c in [amount, unit, food, note]) {
      c.dispose();
    }
  }
}

class _StepRow {
  _StepRow(String text, int? timer)
    : text = TextEditingController(text: text),
      timer = TextEditingController(text: timer == null ? '' : formatNumber(timer / 60));

  final TextEditingController text;

  /// Minuten
  final TextEditingController timer;
  final key = UniqueKey();

  void dispose() {
    text.dispose();
    timer.dispose();
  }
}

/// Rezept anlegen oder ändern; auch für Entwürfe aus dem Import.
class EditorPage extends StatefulWidget {
  const EditorPage({super.key, this.recipe, this.draft});

  /// Vorhandenes Rezept (ändern)
  final Recipe? recipe;

  /// Entwurf (z. B. aus dem Import)
  final RecipeDraft? draft;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final RecipeDraft _d;
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _servings = TextEditingController();
  final _servingsUnit = TextEditingController();
  final _prep = TextEditingController();
  final _cook = TextEditingController();
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _fat = TextEditingController();
  final _carbs = TextEditingController();
  final _notes = TextEditingController();
  final _source = TextEditingController();
  final _tag = TextEditingController();
  final List<_Row> _rows = [];
  final List<_StepRow> _steps = [];
  String? _category;
  bool _saving = false;
  bool _uploading = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _d = widget.draft ?? (widget.recipe == null ? RecipeDraft() : RecipeDraft.fromRecipe(widget.recipe!));
    _name.text = _d.name;
    _description.text = _d.description;
    _servings.text = formatNumber(_d.servings);
    _servingsUnit.text = _d.servingsUnit;
    _prep.text = _d.prepMinutes?.toString() ?? '';
    _cook.text = _d.cookMinutes?.toString() ?? '';
    final n = _d.nutrition;
    for (final (c, v) in [(_kcal, n?.kcal), (_protein, n?.protein), (_fat, n?.fat), (_carbs, n?.carbs)]) {
      c.text = v == null ? '' : formatNumber(v);
    }
    _notes.text = _d.notes;
    _source.text = _d.sourceUrl ?? '';
    _category = _d.category;
    _setIngredients(_d.ingredients);
    for (final s in _d.steps) {
      _addStep(_StepRow(s.text, s.timerSeconds));
    }
    if (_rows.isEmpty) _addRow(_Row.ingredient());
    if (_steps.isEmpty) _addStep(_StepRow('', null));
    // Ein Import-Entwurf gilt als ungespeichert, ein frisch geöffnetes Rezept nicht
    _dirty = widget.draft != null;
  }

  void _markDirty() => _dirty = true;

  void _addRow(_Row r) {
    for (final c in [r.amount, r.unit, r.food, r.note]) {
      c.addListener(_markDirty);
    }
    _rows.add(r);
  }

  void _addStep(_StepRow s) {
    s.text.addListener(_markDirty);
    s.timer.addListener(_markDirty);
    _steps.add(s);
  }

  void _setIngredients(List<Ingredient> list, {bool append = false}) {
    if (!append) {
      for (final r in _rows) {
        r.dispose();
      }
      _rows.clear();
    }
    var section = '';
    for (final i in list) {
      if (i.section != section) {
        section = i.section;
        if (section.isNotEmpty) _addRow(_Row.section(section));
      }
      _addRow(_Row.ingredient(amount: amountInput(i, ','), unit: i.unit, food: i.food, note: i.note));
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _description,
      _servings,
      _servingsUnit,
      _prep,
      _cook,
      _kcal,
      _protein,
      _fat,
      _carbs,
      _notes,
      _source,
      _tag,
    ]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  /// Foto aufnehmen oder wählen; als Titelbild oder als weiteres Foto
  Future<void> _pickImage(ImageSource source, {bool extra = false}) async {
    try {
      final picker = ImagePicker();
      final files = source == ImageSource.gallery && extra
          ? await picker.pickMultiImage(maxWidth: 2400, maxHeight: 2400, imageQuality: 88)
          : [?await picker.pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 88)];
      if (files.isEmpty || !mounted) return;
      setState(() => _uploading = true);
      final kitchen = context.kitchen;
      for (final file in files) {
        if (extra && _d.photos.length >= maxPhotos) break;
        final name = await kitchen.addImage(await file.readAsBytes());
        if (!mounted) return;
        setState(() {
          if (extra) {
            _d.photos.add(name);
          } else {
            _d.image = name;
          }
          _dirty = true;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<String?> _sourceMenu({required bool remove, bool cover = false}) {
    final l = L.of(context);
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!cover) ...[
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(l.takePhoto),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l.choosePhoto),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
            ],
            if (cover)
              ListTile(
                leading: const Icon(Icons.star_outline),
                title: Text(l.useAsCover),
                onTap: () => Navigator.pop(ctx, 'cover'),
              ),
            if (remove)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l.removePhoto),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _photoMenu() async {
    switch (await _sourceMenu(remove: _d.image != null)) {
      case 'camera':
        await _pickImage(ImageSource.camera);
      case 'gallery':
        await _pickImage(ImageSource.gallery);
      case 'remove':
        setState(() {
          _d.image = null;
          _dirty = true;
        });
    }
  }

  Future<void> _addPhotos() async {
    switch (await _sourceMenu(remove: false)) {
      case 'camera':
        await _pickImage(ImageSource.camera, extra: true);
      case 'gallery':
        await _pickImage(ImageSource.gallery, extra: true);
    }
  }

  Future<void> _photoActions(String name) async {
    final action = await _sourceMenu(remove: true, cover: true);
    if (action == null) return;
    setState(() {
      _d.photos.remove(name);
      if (action == 'cover') {
        // Bisheriges Titelbild wird zum weiteren Foto
        if (_d.image != null) _d.photos.insert(0, _d.image!);
        _d.image = name;
      }
      _dirty = true;
    });
  }

  Future<void> _pasteIngredients() async {
    final l = L.of(context);
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.pasteIngredients),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: c,
            autofocus: true,
            minLines: 6,
            maxLines: 14,
            decoration: InputDecoration(hintText: l.pasteIngredientsHint),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.apply)),
        ],
      ),
    );
    c.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    final parsed = parseIngredientLines(text);
    setState(() {
      // Leere Startzeile ersetzen, sonst anhängen
      final onlyEmpty = _rows.length == 1 && !_rows.first.isSection && _rows.first.food.text.isEmpty;
      _setIngredients(parsed, append: !onlyEmpty);
      _dirty = true;
    });
  }

  /// Formular in einen Entwurf übertragen; liefert einen Fehlertext oder null
  String? _collect() {
    final l = L.of(context);
    _d.name = _name.text.trim();
    if (_d.name.isEmpty) return l.errNameMissing;
    _d.description = _description.text.trim();
    final servings = double.tryParse(_servings.text.replaceAll(',', '.'));
    if (servings == null || servings <= 0) return l.errServings;
    _d.servings = servings;
    _d.servingsUnit = _servingsUnit.text.trim();
    int? minutes(TextEditingController c) => int.tryParse(c.text.trim());
    _d.prepMinutes = minutes(_prep);
    _d.cookMinutes = minutes(_cook);
    final nutrition = <double?>[];
    for (final c in [_kcal, _protein, _fat, _carbs]) {
      final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
      if (c.text.trim().isNotEmpty && (v == null || !v.isFinite || v < 0 || v > 100000)) return l.errAmount(c.text);
      nutrition.add(v);
    }
    final [kcal, protein, fat, carbs] = nutrition;
    _d.nutrition = Nutrition(kcal: kcal, protein: protein, fat: fat, carbs: carbs).orNull;
    _d.notes = _notes.text.trim();
    final src = _source.text.trim();
    _d.sourceUrl = src.isEmpty ? null : (src.contains('://') ? src : 'https://$src');
    _d.category = _category;
    final ingredients = <Ingredient>[];
    var section = '';
    for (final r in _rows) {
      if (r.isSection) {
        section = r.food.text.trim();
        continue;
      }
      final food = r.food.text.trim();
      if (food.isEmpty) continue;
      final amount = parseAmount(r.amount.text);
      if (amount == null) return l.errAmount(r.amount.text);
      ingredients.add(
        Ingredient(
          section: section,
          amount: amount.$1,
          amountMax: amount.$2,
          unit: r.unit.text.trim(),
          food: food,
          note: r.note.text.trim(),
        ),
      );
    }
    _d.ingredients = ingredients;
    _d.steps = [
      for (final s in _steps)
        if (s.text.text.trim().isNotEmpty)
          m.Step(s.text.text.trim(), switch (double.tryParse(s.timer.text.replaceAll(',', '.'))) {
            final v? when v > 0 => (v * 60).round(),
            // Kein Timer eingetragen: aus dem Text erkennen („15 Minuten köcheln“)
            _ => s.timer.text.trim().isEmpty ? stepTimer(s.text.text) : null,
          }),
    ];
    return null;
  }

  Future<void> _save() async {
    final problem = _collect();
    if (problem != null) {
      showMessage(context, problem);
      return;
    }
    setState(() => _saving = true);
    final saved = await context.kitchen.save(widget.recipe?.id, _d, base: widget.recipe);
    _dirty = false;
    if (mounted) Navigator.of(context).pop(saved);
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final l = L.of(context);
    return confirm(context, title: l.discardTitle, text: l.discardText, yes: l.discard, danger: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final cats = [...context.kitchen.allCategories];
    if (_category != null && !cats.contains(_category)) cats.add(_category!);

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Text(text, style: t.titleLarge),
    );

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          _dirty = false;
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.recipe == null ? l.newRecipe : l.editRecipe),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving || _uploading ? null : _save,
                child: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(l.save),
              ),
            ),
          ],
        ),
        body: Form(
          onChanged: () => _dirty = true,
          child: Constrained(
            maxWidth: 760,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 60),
              children: [
                InkWell(
                  onTap: _uploading ? null : _photoMenu,
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 180,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RecipeImage(_d.image, thumb: false, radius: 16),
                        Center(
                          child: _uploading
                              ? const CircularProgressIndicator()
                              : Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: p.card.withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.photo_camera_outlined, size: 18),
                                      const SizedBox(width: 6),
                                      Text(_d.image == null ? l.addPhoto : l.changePhoto),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _PhotoStrip(
                  photos: _d.photos,
                  busy: _uploading,
                  onAdd: _d.photos.length < maxPhotos ? _addPhotos : null,
                  onTap: _photoActions,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(labelText: l.recipeName),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  decoration: InputDecoration(labelText: l.description),
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: _category,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: l.category),
                        items: [
                          DropdownMenuItem(value: null, child: Text(l.noCategory)),
                          for (final c in cats) DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) => setState(() {
                          _category = v;
                          _dirty = true;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: l.newCategory,
                      icon: const Icon(Icons.create_new_folder_outlined),
                      onPressed: () async {
                        final name = await askText(
                          context,
                          title: l.newCategory,
                          maxLength: maxCategoryLength,
                          ok: l.add,
                        );
                        if (name != null) {
                          setState(() {
                            _category = name;
                            _dirty = true;
                          });
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _servings,
                        decoration: InputDecoration(labelText: l.servings),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _servingsUnit,
                        decoration: InputDecoration(labelText: l.servingsUnit, hintText: l.servingsUnitHint),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _prep,
                        decoration: InputDecoration(labelText: l.prep, suffixText: l.minutesShort),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _cook,
                        decoration: InputDecoration(labelText: l.cookTime, suffixText: l.minutesShort),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),

                label(l.nutritionPerServing),
                Text(l.nutritionHint, style: t.bodySmall),
                const SizedBox(height: 10),
                for (final pair in [
                  [(_kcal, l.energy, 'kcal'), (_protein, l.protein, 'g')],
                  [(_fat, l.fat, 'g'), (_carbs, l.carbs, 'g')],
                ]) ...[
                  Row(
                    children: [
                      for (final (i, (c, name, unit)) in pair.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: c,
                            decoration: InputDecoration(labelText: name, suffixText: unit),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                ],

                label(l.ingredients),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _rows.length,
                  onReorder: (from, to) => setState(() {
                    if (to > from) to--;
                    _rows.insert(to, _rows.removeAt(from));
                    _dirty = true;
                  }),
                  itemBuilder: (context, i) => _IngredientRow(
                    key: _rows[i].key,
                    row: _rows[i],
                    index: i,
                    onRemove: () => setState(() {
                      _rows.removeAt(i).dispose();
                      _dirty = true;
                    }),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _addRow(_Row.ingredient())),
                      icon: const Icon(Icons.add),
                      label: Text(l.addIngredient),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final name = await askText(context, title: l.addGroup, hint: l.addGroupHint, ok: l.add);
                        if (name != null) setState(() => _addRow(_Row.section(name)));
                      },
                      icon: const Icon(Icons.segment),
                      label: Text(l.addGroup),
                    ),
                    TextButton.icon(
                      onPressed: _pasteIngredients,
                      icon: const Icon(Icons.content_paste),
                      label: Text(l.pasteIngredients),
                    ),
                  ],
                ),

                label(l.preparation),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _steps.length,
                  onReorder: (from, to) => setState(() {
                    if (to > from) to--;
                    _steps.insert(to, _steps.removeAt(from));
                    _dirty = true;
                  }),
                  itemBuilder: (context, i) => _StepEditor(
                    key: _steps[i].key,
                    row: _steps[i],
                    index: i,
                    onRemove: () => setState(() {
                      _steps.removeAt(i).dispose();
                      _dirty = true;
                    }),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _addStep(_StepRow('', null))),
                    icon: const Icon(Icons.add),
                    label: Text(l.addStep),
                  ),
                ),

                label(l.tags),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in _d.tags)
                      InputChip(
                        label: Text(tag),
                        onDeleted: () => setState(() {
                          _d.tags.remove(tag);
                          _dirty = true;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _tag,
                  decoration: InputDecoration(
                    hintText: l.addTagHint,
                    prefixIcon: const Icon(Icons.sell_outlined, size: 18),
                  ),
                  onSubmitted: (v) {
                    final tag = v.trim();
                    if (tag.isEmpty) return;
                    setState(() {
                      if (!_d.tags.any((x) => x.toLowerCase() == tag.toLowerCase())) _d.tags.add(tag);
                      _tag.clear();
                      _dirty = true;
                    });
                  },
                ),

                label(l.notes),
                TextFormField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 8,
                  decoration: InputDecoration(hintText: l.notesHint),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _source,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(labelText: l.sourceUrl),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Griff mit drei Strichen rechts zum Verschieben, wie in GoodsList
class _Grip extends StatelessWidget {
  const _Grip({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
    index: index,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Icon(Icons.drag_handle, color: context.pal.muted),
    ),
  );
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({super.key, required this.row, required this.index, required this.onRemove});

  final _Row row;
  final int index;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    if (row.isSection) {
      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: row.food,
                style: TextStyle(fontWeight: FontWeight.w600, color: p.accentText),
                decoration: InputDecoration(labelText: l.group, filled: true, fillColor: p.soft),
              ),
            ),
            IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onRemove, tooltip: l.remove),
            _Grip(index: index),
          ],
        ),
      );
    }
    const dense = EdgeInsets.symmetric(horizontal: 10, vertical: 11);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 70,
                      child: TextField(
                        controller: row.amount,
                        decoration: InputDecoration(hintText: l.amount, contentPadding: dense),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 70,
                      child: TextField(
                        controller: row.unit,
                        decoration: InputDecoration(hintText: l.unit, contentPadding: dense),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: row.food,
                        decoration: InputDecoration(hintText: l.ingredient, contentPadding: dense),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: row.note,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: l.ingredientNote,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onRemove, tooltip: l.remove),
          _Grip(index: index),
        ],
      ),
    );
  }
}

class _StepEditor extends StatelessWidget {
  const _StepEditor({super.key, required this.row, required this.index, required this.onRemove});

  final _StepRow row;
  final int index;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 26,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${index + 1}',
                style: TextStyle(fontFamily: serif, fontWeight: FontWeight.w600, fontSize: 17, color: p.accentText),
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                TextField(
                  controller: row.text,
                  minLines: 2,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: l.stepHint),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 16, color: p.muted),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: row.timer,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: l.timerMinutes,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onRemove, tooltip: l.remove),
          _Grip(index: index),
        ],
      ),
    );
  }
}

/// Höchstzahl weiterer Fotos (wie im Server)
const maxPhotos = 12;

/// Weitere Fotos im Editor: kleine Vorschauen und ein Feld zum Hinzufügen
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.photos, required this.busy, required this.onAdd, required this.onTap});

  final List<String> photos;
  final bool busy;
  final VoidCallback? onAdd;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    return SizedBox(
      height: 72,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final name in photos)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: busy ? null : () => onTap(name),
                borderRadius: BorderRadius.circular(12),
                child: RecipeImage(name, width: 72, height: 72),
              ),
            ),
          if (onAdd != null)
            InkWell(
              onTap: busy ? null : onAdd,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                constraints: const BoxConstraints(minWidth: 72),
                decoration: BoxDecoration(
                  border: Border.all(color: p.line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, color: p.muted),
                    // Ohne weitere Fotos sagt der Text, wofür das Feld da ist
                    if (photos.isEmpty) ...[
                      const SizedBox(width: 8),
                      Text(l.addMorePhotos, style: TextStyle(color: p.muted)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
