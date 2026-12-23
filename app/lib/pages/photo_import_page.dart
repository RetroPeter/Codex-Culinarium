import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/ocr.dart';
import '../data/ocr_layout.dart';
import '../data/recipe_text.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'text_import_page.dart';

/// Rezept aus einem oder mehreren Fotos: Seite aufnehmen, Text auf dem Gerät lesen,
/// Fundstellen auf dem Foto zeigen, dann weiter zum Prüffenster. Fotos werden nicht gespeichert.
class PhotoImportPage extends StatefulWidget {
  const PhotoImportPage({super.key});

  @override
  State<PhotoImportPage> createState() => _PhotoImportPageState();
}

class _PhotoImportPageState extends State<PhotoImportPage> {
  final _pages = <OcrPage>[];
  final _view = PageController();
  int _page = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _add());
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  List<OcrLine> get _allLines => [for (final p in _pages) ...p.lines];

  Future<void> _add() async {
    final l = L.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(l.takePhoto),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l.choosePhoto),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (source == null) return _leaveIfEmpty();
    try {
      final picker = ImagePicker();
      final files = source == ImageSource.gallery
          ? await picker.pickMultiImage()
          : [?await picker.pickImage(source: ImageSource.camera)];
      if (!mounted) return;
      if (files.isEmpty) return _leaveIfEmpty();
      setState(() => _busy = true);
      var empty = false;
      for (final f in files) {
        final page = await Ocr.read(f.path);
        if (!mounted) return;
        if (page.lines.isEmpty) {
          empty = true;
        } else {
          setState(() => _pages.add(page));
        }
      }
      if (empty) showMessage(context, l.noTextFound);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (_pages.isEmpty) return;
    _page = _pages.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_view.hasClients) _view.jumpToPage(_page);
    });
  }

  /// Auswahl abgebrochen und noch keine Seite da: zurück
  void _leaveIfEmpty() {
    if (_pages.isEmpty) Navigator.of(context).pop();
  }

  void _remove() => setState(() {
    _pages.removeAt(_page);
    if (_page >= _pages.length) _page = _pages.isEmpty ? 0 : _pages.length - 1;
  });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    const night = Color(0xFF0F1A28);
    const light = Palette.parchment;
    final lines = classifyOcr(_allLines);
    var offset = 0;
    final frames = <Widget>[];
    for (final p in _pages) {
      frames.add(_PageView(page: p, lines: lines, offset: offset));
      offset += p.lines.length;
    }
    return Scaffold(
      backgroundColor: night,
      appBar: AppBar(
        backgroundColor: night,
        foregroundColor: light,
        centerTitle: true,
        leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
        title: Text(
          _pages.isEmpty ? l.importFromPhoto : l.pageOf(_page + 1, _pages.length),
          style: const TextStyle(fontFamily: sans, fontSize: 16, fontWeight: FontWeight.w600, color: light),
        ),
        actions: [
          if (_pages.isNotEmpty && !_busy)
            IconButton(tooltip: l.removePhoto, icon: const Icon(Icons.delete_outline), onPressed: _remove),
        ],
      ),
      body: _busy
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: light),
                  const SizedBox(height: 16),
                  Text(l.readingPhoto, style: const TextStyle(color: light)),
                ],
              ),
            )
          : PageView(controller: _view, onPageChanged: (i) => setState(() => _page = i), children: frames),
      bottomNavigationBar: _busy
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Constrained(
                  maxWidth: 700,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.photoStaysHere, style: const TextStyle(color: Color(0xFFC9D3DE))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: light,
                                side: const BorderSide(color: light),
                              ),
                              onPressed: _add,
                              child: Text(_pages.isEmpty ? l.addPhoto : l.morePages),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Palette.coral,
                                foregroundColor: Palette.navy,
                              ),
                              // Frisch zuordnen: Änderungen im Prüffenster sollen das Foto nicht verändern
                              onPressed: _pages.isEmpty ? null : () => openCheck(context, classifyOcr(_allLines)),
                              child: Text(l.next),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Eine Seite mit farbigen Rahmen um Titel, Zutaten und Zubereitung
class _PageView extends StatelessWidget {
  const _PageView({required this.page, required this.lines, required this.offset});

  final OcrPage page;

  /// Zuordnung über alle Seiten; [offset] = Nummer der ersten Zeile dieser Seite
  final List<TextLine> lines;
  final int offset;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final frames = <(Rect, Color, String)>[];
    for (final (kinds, color, name) in [
      ({LineKind.title}, const Color(0xFFF2C46D), l.kindTitle),
      ({LineKind.ingredient, LineKind.group}, const Color(0xFFF2967D), l.ingredients),
      ({LineKind.step}, const Color(0xFF9CC4E4), l.preparation),
    ]) {
      Rect? r;
      for (final line in lines.where((x) => kinds.contains(x.kind))) {
        for (final n in line.source) {
          final i = n - offset;
          if (i < 0 || i >= page.lines.length) continue;
          final box = page.lines[i].box;
          r = r?.expandToInclude(box) ?? box;
        }
      }
      if (r != null) frames.add((r, color, name));
    }
    return InteractiveViewer(
      maxScale: 5,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: AspectRatio(
            aspectRatio: page.aspect,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(page.image, fit: BoxFit.fill, gaplessPlayback: true),
                CustomPaint(painter: _Frames(frames)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Frames extends CustomPainter {
  const _Frames(this.frames);

  final List<(Rect, Color, String)> frames;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (box, color, name) in frames) {
      final r = Rect.fromLTRB(
        box.left * size.width,
        box.top * size.height,
        box.right * size.width,
        box.bottom * size.height,
      ).inflate(5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(5)),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      final label = TextPainter(
        text: TextSpan(
          text: name,
          style: const TextStyle(fontFamily: sans, fontSize: 11, fontWeight: FontWeight.w600, color: Palette.navy),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tag = Rect.fromLTWH(
        r.right - label.width - 12,
        r.top - label.height - 3,
        label.width + 12,
        label.height + 3,
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(tag, topLeft: const Radius.circular(5), topRight: const Radius.circular(5)),
        Paint()..color = color,
      );
      label.paint(canvas, tag.topLeft + const Offset(6, 2));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_Frames old) => old.frames != frames;
}
