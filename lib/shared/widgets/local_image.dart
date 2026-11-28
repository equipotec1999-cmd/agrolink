import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Imagen elegida en el dispositivo. En el teléfono es una ruta de archivo; en la web
/// el selector devuelve un enlace `blob:` que se carga como imagen de red.
Widget localImage(
  String path, {
  BoxFit? fit,
  int? cacheWidth,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  if (kIsWeb) {
    return Image.network(path, fit: fit, errorBuilder: errorBuilder);
  }
  return Image.file(File(path), fit: fit, cacheWidth: cacheWidth, errorBuilder: errorBuilder);
}

/// ¿Sigue existiendo la imagen local? (en la web no hay archivos que revisar).
bool localImageExists(String path) {
  if (kIsWeb) return true;
  return File(path).existsSync();
}
