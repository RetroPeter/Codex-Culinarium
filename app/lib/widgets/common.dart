import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import 'local_image.dart';

/// Fehlercode des Servers als lesbarer Satz.
String errorText(BuildContext context, Object e) {
  final l = L.of(context);
  final code = e is ApiException ? e.code : 'unknown';
  return switch (code) {
    'network' => l.errNetwork,
    'invalid_credentials' => l.errCredentials,
    'too_many_attempts' => l.errTooMany,
    'password_too_short' => l.errPasswordShort,
    'wrong_password' => l.errWrongPassword,
    'password_change_disabled' => l.errPasswordDisabled,
    'already_exists' => l.errExists,
    'forbidden' => l.errForbidden,
    'invalid_url' => l.errInvalidUrl,
    'https_required' => l.errHttpsRequired,
    'certificate_untrusted' => l.errCertificate,
    'wrong_server' => l.errWrongServer,
    'address_not_allowed' => l.errAddressNotAllowed,
    'unreachable' || 'page_error' => l.errPageUnreachable,
    'no_recipe_found' || 'not_a_page' => l.errNoRecipe,
    'too_large' => l.errTooLarge,
    'invalid_image' => l.errInvalidImage,
    'invalid_file' => l.errInvalidFile,
    'ocr_failed' => l.noTextFound,
    'goodslist_not_configured' => l.errGoodslistMissing,
    'wrong_goodslist' => l.errWrongGoodslist,
    'goodslist_unreachable' => l.errGoodslistUnreachable,
    'goodslist_list_not_found' => l.errGoodslistList,
    'goodslist_busy' => l.errGoodslistBusy,
    'cannot_delete_self' || 'cannot_demote_self' => l.errSelf,
    'invalid_name' => l.errName,
    'conflict' => l.errConflict,
    _ => l.errUnknown(code),
  };
}

/// Warum der letzte Abgleich scheiterte
String syncErrorText(L l, String? code) => switch (code) {
  'https_required' => l.errHttpsRequired,
  'certificate_untrusted' => l.errCertificate,
  'wrong_server' => l.errWrongServer,
  _ => l.syncError(code ?? ''),
};

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

void showError(BuildContext context, Object e) => showMessage(context, errorText(context, e));

/// Rezeptfoto vom Server; ohne Foto eine ruhige Fläche mit Löffel.
class RecipeImage extends StatelessWidget {
  const RecipeImage(
    this.name, {
    super.key,
    this.thumb = true,
    this.radius = 12,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
  });

  final String? name;
  final bool thumb;
  final double radius;
  final double? height;
  final double? width;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final placeholder = Container(
      color: p.photo,
      alignment: Alignment.center,
      child: Icon(Icons.restaurant_outlined, color: p.muted.withValues(alpha: 0.5)),
    );
    final kitchen = context.kitchen;
    // Erst die Ablage auf dem Gerät, sonst vom Server
    final local = name == null ? null : localImage(kitchen.imagePath(name!), cacheWidth: thumb ? 480 : null);
    final remote = name == null ? null : kitchen.imageUrl(name!, thumb: thumb);
    final ImageProvider? provider = local ?? (remote == null ? null : NetworkImage(remote));
    final img = provider == null
        ? placeholder
        : Image(
            image: provider,
            fit: fit,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
            frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : ColoredBox(color: p.photo),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(height: height, width: width, child: img),
    );
  }
}

/// Leerer Zustand oder Fehler mit Erklärung und optionaler Aktion
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.text, this.action});

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: p.muted),
              const SizedBox(height: 14),
              Text(title, style: t.titleLarge, textAlign: TextAlign.center),
              if (text != null) ...[
                const SizedBox(height: 8),
                Text(
                  text!,
                  style: t.bodyMedium?.copyWith(color: p.muted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kleine Überschrift in Koralle, wie „SUPPEN“ in der Liste
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding});

  final String text;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding ?? const EdgeInsets.fromLTRB(0, 16, 0, 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: context.pal.accentText),
    ),
  );
}

/// Leiste am unteren Rand mit den Hauptknöpfen einer Seite
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.pal.card,
      border: Border(top: BorderSide(color: context.pal.line)),
    ),
    padding: EdgeInsets.fromLTRB(
      16,
      12,
      16,
      12 + MediaQuery.paddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Constrained(
      maxWidth: 700,
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// Breite begrenzen, damit Inhalte auf Tablet und Web nicht zerfließen
class Constrained extends StatelessWidget {
  const Constrained({super.key, required this.child, this.maxWidth = 760});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    // Nur so hoch wie der Inhalt, damit es auch in Leisten unten passt
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Rückfrage mit Ja/Nein; liefert true bei Ja
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  bool danger = false,
}) async {
  final l = L.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: text == null ? null : Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: TextButton.styleFrom(foregroundColor: ctx.pal.muted),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: danger
              ? FilledButton.styleFrom(backgroundColor: const Color(0xFFC0392B), foregroundColor: Colors.white)
              : null,
          child: Text(yes),
        ),
      ],
    ),
  );
  return r == true;
}

/// Einzeiliges Eingabefeld im Dialog; liefert den Text oder null. [maxLength] ist die Grenze des
/// Servers: Mehr nimmt das Feld nicht an, sonst lehnte er die Eingabe später ab.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  int? maxLength,
  required String ok,
}) async {
  final c = TextEditingController(text: initial);
  final l = L.of(context);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        inputFormatters: [if (maxLength != null) LengthLimitingTextInputFormatter(maxLength)],
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          style: TextButton.styleFrom(foregroundColor: ctx.pal.muted),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ok)),
      ],
    ),
  );
  c.dispose();
  final t = r?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
