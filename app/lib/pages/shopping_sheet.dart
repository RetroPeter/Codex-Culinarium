import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/scope.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Einkaufszeile: Zutat und Menge, wie sie an GoodsList geht
class ShopItem {
  ShopItem(this.food, this.amount, {required this.unit, this.detail, this.checked = true});

  final String food;
  final String amount;
  final String unit;

  /// Gleiche Zutat mit gleicher Einheit, unabhängig von der Menge
  String get key => '${food.toLowerCase()}|$unit';

  /// Kleingedrucktes darunter (z. B. für welche Rezepte)
  final String? detail;
  bool checked;
}

/// Blatt über dem Rezept: abhaken, was gekauft werden muss, und an GoodsList schicken.
Future<void> showShoppingSheet(BuildContext context, Recipe r, double factor) {
  final l = L.of(context);
  final items = [
    for (final i in r.ingredients)
      ShopItem(
        i.food,
        amountText(i, factor, decimal: l.decimal),
        unit: i.unit,
        detail: i.note.isEmpty ? null : i.note,
      ),
  ];
  final servings = formatNumber(r.servings * factor, decimal: l.decimal);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => ShoppingList(
      title: l.shop,
      subtitle: '${r.name} · $servings ${r.servingsUnit.isEmpty ? l.servings : r.servingsUnit}',
      items: items,
      sheet: true,
    ),
  );
}

/// Abhakliste mit „An GoodsList“; als Blatt (Rezept) oder als Seite (Einkauf-Reiter).
class ShoppingList extends StatefulWidget {
  const ShoppingList({
    super.key,
    required this.title,
    this.subtitle,
    required this.items,
    this.sheet = false,
    this.header,
    this.bought,
    this.onBought,
  });

  final String title;
  final String? subtitle;
  final List<ShopItem> items;
  final bool sheet;

  /// Zusätzlicher Inhalt über der Liste (z. B. Wochenwahl)
  final Widget? header;

  /// Ohne GoodsList wird die Liste zur einfachen Einkaufsliste: abgehakt = gekauft
  final Set<String>? bought;
  final ValueChanged<Set<String>>? onBought;

  @override
  State<ShoppingList> createState() => _ShoppingListState();
}

class _ShoppingListState extends State<ShoppingList> {
  /// Name der Liste bzw. Hinweis; null = noch unbekannt
  String? _target;
  bool _configured = false;
  bool _known = false;
  bool _sending = false;
  late final Set<String> _bought = {...?widget.bought};

  /// Einfache Einkaufsliste statt Auswahl für GoodsList
  bool get _plain => _known && !_configured && widget.onBought != null;

  void _toggle(ShopItem i) {
    setState(() {
      if (_plain) {
        if (!_bought.remove(i.key)) _bought.add(i.key);
        widget.onBought!({..._bought});
      } else {
        i.checked = !i.checked;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadStatus());
  }

  Future<void> _loadStatus() async {
    final l = L.of(context);
    if (!kIsWeb) {
      final t = context.settings.goodsTarget;
      setState(() {
        _configured = t.complete;
        _known = true;
        _target = t.complete ? Uri.tryParse(t.url)?.authority ?? t.url : l.goodslistNotSet;
      });
      return;
    }
    try {
      final j = await context.session.api.get<Map<String, dynamic>>('/shopping');
      if (!mounted) return;
      setState(() {
        _configured = j['configured'] == true;
        _known = true;
        _target = _configured ? (j['list_name'] as String? ?? l.goodslistUnnamed) : l.goodslistNotSet;
      });
    } catch (e) {
      if (mounted) setState(() => _target = errorText(context, e));
    }
  }

  Future<void> _send() async {
    final l = L.of(context);
    final chosen = [
      for (final i in widget.items)
        if (i.checked) (i.food, i.amount),
    ];
    if (chosen.isEmpty) return;
    setState(() => _sending = true);
    try {
      final (added, skipped, queued) = await context.kitchen.sendToShopping(chosen);
      if (!mounted) return;
      showMessage(
        context,
        queued > 0
            ? l.shoppingQueued(queued)
            : skipped > 0
            ? l.sentWithSkipped(added, skipped)
            : l.sent(added),
      );
      if (widget.sheet) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    final count = widget.items.where((i) => i.checked).length;
    final configured = _configured;

    final list = ListView(
      shrinkWrap: widget.sheet,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      children: [
        if (widget.header != null) widget.header!,
        for (final i in widget.items)
          InkWell(
            onTap: () => _toggle(i),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.line)),
              ),
              child: Row(
                children: [
                  Checkbox(value: _plain ? _bought.contains(i.key) : i.checked, onChanged: (_) => _toggle(i)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i.food,
                          style: _plain
                              ? TextStyle(
                                  color: _bought.contains(i.key) ? p.muted : p.ink,
                                  decoration: _bought.contains(i.key) ? TextDecoration.lineThrough : null,
                                )
                              : TextStyle(color: i.checked ? p.ink : p.muted),
                        ),
                        if (i.detail != null) Text(i.detail!, style: t.bodySmall),
                      ],
                    ),
                  ),
                  Text(
                    i.amount,
                    style: TextStyle(color: p.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ),
          ),
        if (_known && !_plain)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(l.uncheckedHint, style: t.bodySmall),
          ),
      ],
    );

    final footer = Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + (widget.sheet ? MediaQuery.paddingOf(context).bottom : 0)),
      decoration: BoxDecoration(
        color: p.card,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(l.goodslistTarget, style: t.bodySmall),
              const Spacer(),
              Flexible(
                child: Text(
                  _target ?? '…',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    color: configured ? p.ink : p.accentText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: Palette.navy),
              onPressed: !configured || count == 0 || _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_outlined, size: 18),
              label: Text(l.sendToGoodslist(count)),
            ),
          ),
        ],
      ),
    );

    final title = Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: t.headlineSmall),
          if (widget.subtitle != null) Text(widget.subtitle!, style: t.bodySmall),
        ],
      ),
    );

    if (widget.sheet) {
      return SafeArea(
        top: false,
        bottom: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              Flexible(child: list),
              footer,
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        // Leiste nur, wenn GoodsList eingerichtet ist
        if (_known && !_plain) footer,
      ],
    );
  }
}
