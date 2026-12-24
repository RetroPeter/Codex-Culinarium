import 'dart:io';

/// Eine Datei, die nie halb geschrieben stehen bleibt: Der neue Inhalt geht erst in eine Kopie
/// und ersetzt dann die Datei. Schreibvorgänge laufen nacheinander, nie gleichzeitig. Zwei
/// gleichzeitige würden sich die Kopie teilen und die Datei unlesbar hinterlassen.
class SafeFile {
  SafeFile(this.file);

  final File file;
  Future<void> _last = Future.value();

  /// Schreibt [content]. Läuft schon ein Vorgang, kommt dieser danach an die Reihe.
  Future<void> write(String content) {
    final done = _last.then((_) => _replace(content));
    // Ein Fehler gehört dem Aufrufer und hält die nächsten Vorgänge nicht auf
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _replace(String content) async {
    final part = File('${file.path}.part');
    await part.writeAsString(content, flush: true);
    await part.rename(file.path);
  }
}
