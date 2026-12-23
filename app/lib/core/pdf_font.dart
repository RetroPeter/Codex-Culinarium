import 'dart:typed_data';

import 'package:pdf/pdf.dart';
// Diese Bausteine gibt das Paket nicht nach außen
// ignore_for_file: implementation_imports
import 'package:pdf/src/pdf/format/array.dart';
import 'package:pdf/src/pdf/format/dict.dart';
import 'package:pdf/src/pdf/format/num.dart';
import 'package:pdf/src/pdf/format/string.dart';
import 'package:pdf/widgets.dart' as pw;

/// Schrift für PDFs, deren Buchstabenbreiten auch einfache Drucker verstehen: Das Paket legt sie als
/// Verweis auf ein eigenes Objekt ab, manche Drucker lesen das nicht und schieben alle Zeichen ineinander.
class PrintFont extends pw.TtfFont {
  PrintFont(super.data);

  @override
  PdfFont buildFont(PdfDocument pdfDocument) => _InlineWidthsFont(pdfDocument, data);
}

class _InlineWidthsFont extends PdfTtfFont {
  _InlineWidthsFont(super.pdfDocument, super.bytes);

  @override
  void prepare() {
    super.prepare();
    final font = (params['/DescendantFonts']! as PdfArray).values.single as PdfDict;
    font['/W'] = PdfArray([const PdfNum(0), widthsObject.params]);
    font['/CIDSystemInfo'] = PdfDict.values({
      '/Registry': PdfString.fromString('Adobe'),
      '/Ordering': PdfString.fromString('Identity'),
      '/Supplement': const PdfNum(0),
    });
  }
}

const _fractions = {'½': '1/2', '¼': '1/4', '¾': '3/4', '⅓': '1/3', '⅔': '2/3', '⅕': '1/5', '⅛': '1/8'};

/// Bruchzeichen fehlen in der Schrift und kämen als Kästchen: „1½“ → „1 1/2“
String printable(String s) => s.replaceAllMapped(
  RegExp('(\\d?)([${_fractions.keys.join()}])'),
  (m) => '${m[1]!.isEmpty ? '' : '${m[1]} '}${_fractions[m[2]]}',
);

/// Fertige Seitenbilder als PDF: Schriften spielen für den Drucker dann keine Rolle mehr.
Future<Uint8List> pagesAsPdf(List<Uint8List> pngs) {
  final doc = pw.Document();
  for (final png in pngs) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Container(
          color: PdfColors.white,
          child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill),
        ),
      ),
    );
  }
  return doc.save();
}
