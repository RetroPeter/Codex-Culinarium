import 'package:flutter/material.dart';

import '../data/recipe_text.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'editor_page.dart';
import 'recipe_page.dart';

/// Rezept aus einem eingefügten oder geteilten Text (WhatsApp, E-Mail, PDF)
class TextImportPage extends StatefulWidget {
  const TextImportPage({super.key, this.initial = ''});

  final String initial;

  @override
  State<TextImportPage> createState() => _TextImportPageState();
}

class _TextImportPageState extends State<TextImportPage> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.importFromText)),
      bottomNavigationBar: BottomAction(
        child: ValueListenableBuilder(
          valueListenable: _text,
          builder: (context, v, _) => FilledButton(
            onPressed: v.text.trim().isEmpty ? null : () => openCheck(context, splitRecipeText(v.text)),
            child: Text(l.next),
          ),
        ),
      ),
      body: Constrained(
        maxWidth: 760,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.textExplain, style: TextStyle(color: context.pal.muted, height: 1.45)),
              const SizedBox(height: 12),
              Expanded(
                child: TextField(
                  controller: _text,
                  autofocus: widget.initial.isEmpty,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zeigt die Zuordnung zum Prüfen; danach öffnet sich der Editor.
Future<void> openCheck(BuildContext context, List<TextLine> lines) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _CheckPage(lines: lines)));

/// Erkannte Zeilen mit ihrer Bedeutung; ein Tipp rechts ändert sie.
class _CheckPage extends StatefulWidget {
  const _CheckPage({required this.lines});

  final List<TextLine> lines;

  @override
  State<_CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<_CheckPage> {
  Future<void> _next() async {
    final navigator = Navigator.of(context);
    final saved = await navigator.push(
      MaterialPageRoute(builder: (_) => EditorPage(draft: draftFromLines(widget.lines))),
    );
    if (saved == null || !mounted) return;
    showMessage(context, L.of(context).recipeSaved);
    navigator.popUntil((r) => r.isFirst);
    await navigator.push(MaterialPageRoute(builder: (_) => RecipePage(id: saved.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final names = {
      LineKind.title: l.kindTitle,
      LineKind.servings: l.kindServings,
      LineKind.time: l.kindTime,
      LineKind.nutrition: l.nutrition,
      LineKind.group: l.kindGroup,
      LineKind.ingredient: l.kindIngredient,
      LineKind.step: l.kindStep,
      LineKind.note: l.notes,
      LineKind.skip: l.kindSkip,
    };
    final unsure = widget.lines.any((x) => x.unsure);
    return Scaffold(
      appBar: AppBar(title: Text(l.checkTitle)),
      bottomNavigationBar: BottomAction(
        child: FilledButton(onPressed: _next, child: Text(l.toRecipe)),
      ),
      body: Constrained(
        maxWidth: 760,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          itemCount: widget.lines.length + 1,
          separatorBuilder: (_, i) => i == 0 ? const SizedBox(height: 8) : const Divider(),
          itemBuilder: (context, i) {
            if (i == 0) {
              return Text(
                unsure ? '${l.checkExplain} ${l.checkUnsure}' : l.checkExplain,
                style: TextStyle(color: p.muted, height: 1.45),
              );
            }
            final line = widget.lines[i - 1];
            final skip = line.kind == LineKind.skip;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  if (line.unsure)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(Icons.error_outline, size: 18, color: p.accentText, semanticLabel: l.checkUnsure),
                    ),
                  Expanded(
                    child: Text(
                      line.text,
                      style: line.kind == LineKind.title
                          ? Theme.of(context).textTheme.titleLarge
                          : TextStyle(
                              fontSize: 15,
                              height: 1.35,
                              color: skip ? p.muted : p.ink,
                              fontWeight: line.kind == LineKind.group ? FontWeight.w600 : null,
                              decoration: skip ? TextDecoration.lineThrough : null,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PopupMenuButton<LineKind>(
                    initialValue: line.kind,
                    tooltip: names[line.kind],
                    onSelected: (k) => setState(() => line.kind = k),
                    itemBuilder: (_) => [
                      for (final e in names.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    // Tippfläche 44 hoch, sichtbar nur das Feld
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                        decoration: BoxDecoration(
                          color: skip ? p.accent.withValues(alpha: 0.22) : p.soft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(names[line.kind]!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            const Icon(Icons.expand_more, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
