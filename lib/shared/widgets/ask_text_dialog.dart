import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Diálogo simple para pedir un texto con un título y un hint. Devuelve null si se cancela.
/// Usado por acciones de moderación: motivo del rechazo, nota del reporte, etc.
Future<String?> askText(BuildContext context, {required String title, required String hint, bool required = true, int minLength = 3}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 300,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancelar')),
          TextButton(
            onPressed: required && controller.text.trim().length < minLength
                ? null
                : () => Navigator.of(dialog).pop(controller.text.trim()),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    ),
  );
}

/// Pide un motivo con opciones rápidas (toca una) y un detalle opcional.
/// Devuelve «Opción. Detalle», solo la opción, o solo el texto si no eligió ninguna.
Future<String?> askReasonWithPresets(
  BuildContext context, {
  required String title,
  required List<String> presets,
  String hint = 'Detalle (opcional)',
}) {
  final controller = TextEditingController();
  String? picked;
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) {
        final detail = controller.text.trim();
        final ready = picked != null || detail.length >= 5;
        return AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in presets)
                      GestureDetector(
                        onTap: () => setState(() => picked = picked == p ? null : p),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: picked == p ? AppColors.lime : AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: picked == p ? AppColors.lime : AppColors.line, width: 1.2),
                          ),
                          child: Text(
                            p,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: picked == p ? FontWeight.w700 : FontWeight.w500,
                              color: picked == p ? AppColors.ink : AppColors.text,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLength: 240,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: hint),
                ),
                const Text('Se le muestra a la persona y le llega en la notificación.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancelar')),
            TextButton(
              onPressed: ready
                  ? () => Navigator.of(dialog).pop(
                        [if (picked != null) picked!, if (detail.isNotEmpty) detail].join('. '),
                      )
                  : null,
              child: const Text('Rechazar'),
            ),
          ],
        );
      },
    ),
  );
}
