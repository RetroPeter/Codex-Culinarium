import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Dateien der App auf dem Gerät: Datenbestand als JSON und Rezeptfotos.
class LocalFiles {
  LocalFiles._(this._dir);

  final Directory _dir;

  /// Auf dem Gerät bleibt alles erhalten
  static const persistent = true;

  static Future<LocalFiles> open() async =>
      at(Directory('${(await getApplicationSupportDirectory()).path}/culinarium'));

  /// Ablage in einem bestimmten Ordner (Tests)
  static Future<LocalFiles> at(Directory dir) async {
    await Directory('${dir.path}/images').create(recursive: true);
    return LocalFiles._(dir);
  }

  File get _db => File('${_dir.path}/daten.json');

  Future<String?> readDb() async => await _db.exists() ? _db.readAsString() : null;

  /// Kopie einer beschädigten Datei beiseitelegen, bevor sie überschrieben wird
  Future<void> keepDamagedDb() => _db.copy('${_dir.path}/daten-defekt-${DateTime.now().millisecondsSinceEpoch}.json');

  /// Erst in eine Kopie schreiben, dann ersetzen: ein Absturz hinterlässt nie eine halbe Datei
  Future<void> writeDb(String json) async {
    final part = File('${_db.path}.part');
    await part.writeAsString(json, flush: true);
    await part.rename(_db.path);
  }

  File _image(String name) => File('${_dir.path}/images/$name.jpg');

  String? imagePath(String name) {
    final f = _image(name);
    return f.existsSync() ? f.path : null;
  }

  bool hasImage(String name) => _image(name).existsSync();

  Future<void> saveImage(String name, List<int> bytes) async {
    final part = File('${_image(name).path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(_image(name).path);
  }

  Future<List<int>?> readImage(String name) async {
    final f = _image(name);
    return await f.exists() ? f.readAsBytes() : null;
  }

  /// Fotos, die kein Rezept mehr braucht
  Future<void> removeImagesExcept(Set<String> keep) async {
    await for (final e in Directory('${_dir.path}/images').list()) {
      final name = e.uri.pathSegments.last.replaceAll('.jpg', '');
      if (e is File && !keep.contains(name) && !e.path.endsWith('.part')) await e.delete();
    }
  }
}
