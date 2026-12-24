import 'dart:isolate';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/kitchen.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'models.dart';
import 'pdf_font.dart';

/// Rezeptblatt über den Druckdialog des Systems; dort lässt es sich auch als PDF sichern.
Future<void> printRecipe(Recipe r, {required Kitchen kitchen, required L l, double factor = 1}) async {
  final bytes = await recipePdf(r, kitchen: kitchen, l: l, factor: factor);
  // Im Browser druckt der Browser selbst; in der App geht jede Seite als Bild an den Drucker
  final Uint8List pages;
  if (kIsWeb) {
    pages = bytes;
  } else {
    final images = [await for (final page in Printing.raster(bytes, dpi: 300)) await page.toPng()];
    pages = await Isolate.run(() => pagesAsPdf(images));
  }
  await Printing.layoutPdf(name: r.name, onLayout: (_) => pages);
}

/// Rezeptblatt (DIN A4) als PDF, mit den gerade eingestellten Mengen
Future<Uint8List> recipePdf(Recipe r, {required Kitchen kitchen, required L l, double factor = 1}) async {
  final serif = PrintFont(await rootBundle.load('assets/fonts/Fraunces-600.ttf'));
  final sans = PrintFont(await rootBundle.load('assets/fonts/InstrumentSans-400.ttf'));
  final bold = PrintFont(await rootBundle.load('assets/fonts/InstrumentSans-600.ttf'));
  final logo = await rootBundle.loadString('assets/logo/querlogo.svg');
  final photo = r.image == null ? null : await kitchen.imageBytes(r.image!);

  const ink = PdfColor.fromInt(0xFF16324F);
  const muted = PdfColor.fromInt(0xFF5B6675);
  const accent = PdfColor.fromInt(0xFFB4513A);
  const line = PdfColor.fromInt(0xFFDDD5C4);

  final servings = r.servings * factor;
  final meta = [
    '${formatAmount(servings, '', decimal: l.decimal)} ${r.servingsUnit.isEmpty ? l.servings : r.servingsUnit}',
    if (r.prepMinutes != null) '${l.prep} ${formatMinutes(r.prepMinutes!, min: l.minutesShort, hour: l.hoursShort)}',
    if (r.cookMinutes != null)
      '${l.cookTime} ${formatMinutes(r.cookMinutes!, min: l.minutesShort, hour: l.hoursShort)}',
    ?r.category,
  ].join('  ·  ');

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(font: serif, fontSize: 15, color: ink),
    ),
  );

  final ingredients = <pw.Widget>[];
  var section = '';
  for (final i in r.ingredients) {
    if (i.section != section) {
      section = i.section;
      if (section.isNotEmpty) {
        ingredients.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
            child: pw.Text(
              printable(section),
              style: pw.TextStyle(font: bold, fontSize: 10, color: accent),
            ),
          ),
        );
      }
    }
    ingredients.add(
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: line, width: 0.5)),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 62,
              child: pw.Text(
                printable(amountText(i, factor, decimal: l.decimal)),
                style: pw.TextStyle(font: bold, fontSize: 10),
              ),
            ),
            pw.Expanded(child: pw.Text(printable(foodText(i)), style: const pw.TextStyle(fontSize: 10))),
          ],
        ),
      ),
    );
  }

  final doc = pw.Document(
    title: r.name,
    theme: pw.ThemeData.withFont(base: sans, bold: bold),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.SvgImage(svg: logo, height: 22),
          if (ctx.pagesCount > 1)
            pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: muted)),
        ],
      ),
      build: (ctx) => [
        pw.Text(
          printable(r.name),
          style: pw.TextStyle(font: serif, fontSize: 24, color: ink),
        ),
        if (r.description.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(printable(r.description), style: const pw.TextStyle(fontSize: 10.5, color: muted)),
          ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 10),
          child: pw.Text(printable(meta), style: const pw.TextStyle(fontSize: 9.5, color: muted)),
        ),
        if (r.nutrition != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(
              '${l.nutrition} ${l.perServing}: ${nutritionText(r.nutrition, l)}',
              style: const pw.TextStyle(fontSize: 9.5, color: muted),
            ),
          ),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 5,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [heading(l.ingredients), ...ingredients],
              ),
            ),
            if (photo != null) ...[
              pw.SizedBox(width: 18),
              pw.Expanded(
                flex: 4,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 14),
                  child: pw.ClipRRect(
                    horizontalRadius: 6,
                    verticalRadius: 6,
                    child: pw.Image(pw.MemoryImage(Uint8List.fromList(photo)), fit: pw.BoxFit.cover, height: 170),
                  ),
                ),
              ),
            ],
          ],
        ),
        heading(l.preparation),
        for (final (n, s) in r.steps.indexed)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 7),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 22,
                  child: pw.Text(
                    '${n + 1}.',
                    style: pw.TextStyle(font: serif, fontSize: 11, color: accent),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(printable(s.text), style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2)),
                ),
              ],
            ),
          ),
        if (r.notes.isNotEmpty) ...[
          heading(l.notes),
          pw.Text(printable(r.notes), style: const pw.TextStyle(fontSize: 10)),
        ],
        if (r.sourceUrl != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 14),
            child: pw.Text(
              '${l.source}: ${r.sourceName ?? ''} ${r.sourceUrl}'.trim(),
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
          ),
      ],
    ),
  );
  return doc.save();
}
