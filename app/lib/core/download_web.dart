import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Datei herunterladen wie bei einem Link mit `download`
Future<bool> saveBytes(String name, List<int> bytes) async {
  final blob = web.Blob([Uint8List.fromList(bytes).toJS].toJS, web.BlobPropertyBag(type: 'application/json'));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
