import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Datei speichern: das System fragt nach dem Ort. Liefert false, wenn abgebrochen.
Future<bool> saveBytes(String name, List<int> bytes) async {
  final uri = await FilePicker.saveFile(fileName: name, bytes: Uint8List.fromList(bytes), mimeType: 'application/json');
  return uri != null;
}
