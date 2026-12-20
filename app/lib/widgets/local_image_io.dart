import 'dart:io';

import 'package:flutter/widgets.dart';

/// Foto aus der Ablage auf dem Gerät
ImageProvider? localImage(String? path, {int? cacheWidth}) {
  if (path == null) return null;
  final img = FileImage(File(path));
  return cacheWidth == null ? img : ResizeImage(img, width: cacheWidth, policy: ResizeImagePolicy.fit);
}
