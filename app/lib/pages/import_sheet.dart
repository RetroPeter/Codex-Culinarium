import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../data/recipe_parser.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'editor_page.dart';
import 'recipe_page.dart';

/// Rezept aus einem Link holen: der Server liest die Seite, die App zeigt den Entwurf im Editor.
/// Gibt es ein Rezept von derselben Adresse schon, fragt die App vorher nach.
Future<void> showImportSheet(BuildContext context) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _ImportSheet(),
  );
  if (saved == true && context.mounted) showMessage(context, L.of(context).recipeSaved);
}

class _ImportSheet extends StatefulWidget {
  const _ImportSheet();

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  final _url = TextEditingController();
  bool _busy = false;
  String? _error;

  /// Schon nachgefragt? Dann nach einer Weiterleitung nicht noch einmal
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _fromClipboard();
  }

  /// Steht ein Link in der Zwischenablage, gleich eintragen
  Future<void> _fromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (mounted &&
          _url.text.isEmpty &&
          (text.startsWith('http://') || text.startsWith('https://')) &&
          !text.contains(' ')) {
        setState(() => _url.text = text);
      }
    } catch (_) {
      // Zwischenablage nicht lesbar (z. B. im Browser ohne Erlaubnis)
    }
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final l = L.of(context);
    var link = _url.text.trim();
    if (link.isEmpty) return;
    if (!link.contains('://')) link = 'https://$link';
    _asked = false;
    if (!await _goOn(link)) return;
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (draft, complete, photoError) = await context.kitchen.importUrl(link);
      if (!mounted) return;
      // Nach einer Weiterleitung kann die Seite eine andere Adresse haben
      final moved = draft.sourceUrl;
      if (!_asked && moved != null && sourceKey(moved) != sourceKey(link) && !await _goOn(moved)) return;
      if (!mounted) return;
      final notes = [if (!complete) l.importIncomplete, if (photoError != null) l.importNoPhoto(photoError)];
      if (notes.isNotEmpty) showMessage(context, notes.join('\n'));
      final navigator = Navigator.of(context);
      final saved = await navigator.push(MaterialPageRoute(builder: (_) => EditorPage(draft: draft)));
      if (saved != null && mounted) {
        navigator.pop(true);
        await navigator.push(MaterialPageRoute(builder: (_) => RecipePage(id: saved.id)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Gibt es das Rezept schon? Dann: Vorhandenes öffnen, trotzdem neu anlegen oder abbrechen.
  /// Liefert true, wenn der Import weitergehen soll.
  Future<bool> _goOn(String link) async {
    final known = recipeFromSource(context.kitchen.recipes, link);
    if (known == null) return true;
    _asked = true;
    final choice = await showDialog<_Duplicate>(
      context: context,
      builder: (ctx) {
        final l = L.of(ctx);
        return AlertDialog(
          title: Text(l.duplicateTitle),
          content: Text(l.duplicateText(known.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(foregroundColor: ctx.pal.muted),
              child: Text(l.cancel),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, _Duplicate.create), child: Text(l.duplicateCreate)),
            FilledButton(onPressed: () => Navigator.pop(ctx, _Duplicate.open), child: Text(l.duplicateOpen)),
          ],
        );
      },
    );
    if (choice == _Duplicate.open && mounted) _open(known);
    return choice == _Duplicate.create;
  }

  void _open(Recipe known) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => RecipePage(id: known.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.importFromLink, style: t.headlineSmall),
          const SizedBox(height: 6),
          Text(l.importExplain, style: t.bodySmall),
          const SizedBox(height: 14),
          TextField(
            controller: _url,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _import(),
            decoration: InputDecoration(hintText: 'https://…', prefixIcon: const Icon(Icons.link, size: 20)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: Color(0xFFC0392B))),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _import,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(l.importButton),
          ),
        ],
      ),
    );
  }
}

enum _Duplicate { open, create }
