import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models.dart';
import '../core/print_recipe.dart';
import '../core/scope.dart';
import '../core/send_recipe.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Rezept verschicken: als Text oder PDF über das Teilen-Menü des Geräts.
/// Im Browser wird der Text kopiert und das PDF heruntergeladen.
Future<void> showSendSheet(BuildContext context, Recipe recipe, double factor) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _SendSheet(recipe: recipe, factor: factor),
);

class _SendSheet extends StatefulWidget {
  const _SendSheet({required this.recipe, required this.factor});

  final Recipe recipe;
  final double factor;

  @override
  State<_SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<_SendSheet> {
  // Aus, weil manche Messenger lange Texte unter einem Foto abschneiden
  bool _photo = false;
  bool _busy = false;

  /// Dateiname aus dem Rezeptnamen, ohne Zeichen, die Dateisysteme nicht mögen
  String get _fileName {
    final n = widget.recipe.name.replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '').trim();
    return n.isEmpty ? 'Rezept' : n;
  }

  Future<void> _send(Future<void> Function(Rect origin) action) async {
    // iPad: Das Teilen-Menü braucht die Stelle, an der es aufklappt
    final box = context.findRenderObject()! as RenderBox;
    final origin = Rect.fromCenter(center: box.localToGlobal(box.size.center(Offset.zero)), width: 2, height: 2);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action(origin);
      if (mounted) navigator.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
  }

  Future<void> _asText(Rect origin) async {
    final l = L.of(context);
    final r = widget.recipe;
    final text = recipeAsText(r, l, factor: widget.factor);
    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) showMessage(context, l.textCopied);
      return;
    }
    final photo = _photo && r.image != null ? await context.kitchen.imageBytes(r.image!) : null;
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: r.name,
        sharePositionOrigin: origin,
        files: photo == null ? null : [XFile.fromData(Uint8List.fromList(photo), mimeType: 'image/jpeg')],
        fileNameOverrides: photo == null ? null : ['$_fileName.jpg'],
      ),
    );
  }

  Future<void> _asPdf(Rect origin) async {
    final bytes = await recipePdf(widget.recipe, kitchen: context.kitchen, l: L.of(context), factor: widget.factor);
    await Printing.sharePdf(bytes: bytes, filename: '$_fileName.pdf', bounds: origin);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final r = widget.recipe;
    final preview = recipeAsText(r, l, factor: widget.factor);
    Widget tile(IconData icon, String title, String hint, Future<void> Function(Rect) action) => ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: !_busy,
      leading: Icon(icon, color: p.accentText),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(hint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _send(action),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.sendRecipe, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(l.sendAmounts(servingsText(r, l, widget.factor)), style: TextStyle(color: p.muted)),
            const SizedBox(height: 14),
            Container(
              constraints: const BoxConstraints(maxHeight: 190),
              decoration: BoxDecoration(
                color: p.card,
                border: Border.all(color: p.line),
                borderRadius: BorderRadius.circular(14),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Text(preview, style: const TextStyle(height: 1.5)),
              ),
            ),
            const SizedBox(height: 6),
            if (!kIsWeb && r.image != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.sendWithPhoto),
                subtitle: Text(l.sendWithPhotoHint),
                value: _photo,
                onChanged: _busy ? null : (v) => setState(() => _photo = v),
              ),
            const Divider(),
            tile(Icons.notes, kIsWeb ? l.copyText : l.asText, l.asTextHint, _asText),
            const Divider(),
            tile(Icons.picture_as_pdf_outlined, l.asPdf, l.asPdfHint, _asPdf),
          ],
        ),
      ),
    );
  }
}
