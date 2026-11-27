import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/listings/domain/listing_draft.dart';
import '../widgets/agro_widgets.dart';

/// Tipos aceptados para documentos de una publicación (los mismos que valida la API).
const documentExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];
const maxDocumentBytes = 10 * 1024 * 1024;

/// Abre el selector de archivos del teléfono y devuelve el documento leído, o null si se canceló
/// o no es válido (avisa al usuario con un snack).
Future<DraftDocument?> pickListingDocument(BuildContext context) async {
  try {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: documentExtensions);
    if (file == null) return null;
    final ext = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : '';
    if (!documentExtensions.contains(ext)) {
      if (context.mounted) showAgroSnack(context, 'Elige un PDF o una imagen (JPG, PNG, WEBP)', emoji: '⚠️');
      return null;
    }
    final bytes = Uint8List.fromList(await file.readAsBytes());
    if (bytes.length > maxDocumentBytes) {
      if (context.mounted) showAgroSnack(context, 'El documento pesa más de 10 MB', emoji: '⚠️');
      return null;
    }
    return DraftDocument(name: file.name, bytes: bytes);
  } catch (_) {
    if (context.mounted) showAgroSnack(context, 'No se pudo abrir el archivo', emoji: '⚠️');
    return null;
  }
}

/// Abre un documento ya subido (enlace temporal) en el visor del teléfono.
Future<void> openDocumentUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showAgroSnack(context, 'No se pudo abrir el documento', emoji: '⚠️');
}
