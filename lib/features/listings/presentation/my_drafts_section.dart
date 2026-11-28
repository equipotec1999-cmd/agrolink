
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../catalog/data/catalog_repository.dart';
import '../application/listing_draft_controller.dart';
import '../data/local_drafts.dart';
import '../../../shared/widgets/local_image.dart';

/// «Mis borradores» del perfil: publicaciones a medias guardadas en el teléfono (7 días).
class MyDraftsSection extends ConsumerWidget {
  const MyDraftsSection({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, SavedDraft d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Borrar borrador?'),
        content: const Text('Se pierde lo que llevabas de esta publicación.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(localDraftsRepositoryProvider).delete(d.id);
    ref.invalidate(localDraftsProvider);
  }

  Future<void> _continue(BuildContext context, WidgetRef ref, SavedDraft d) async {
    ref.read(listingDraftProvider.notifier).load(d.draft, id: d.id, step: d.step);
    await context.push('/create');
    ref.invalidate(localDraftsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(localDraftsProvider);
    final catalog = ref.watch(catalogProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Mis borradores', style: AppText.h3),
        const SizedBox(height: 12),
        drafts.when(
          loading: () => const SizedBox(height: 40, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
          error: (e, _) => Text('No pudimos leer tus borradores', style: AppText.muted.copyWith(color: AppColors.danger)),
          data: (items) => items.isEmpty
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.line, width: 1.2),
                  ),
                  child: const Text(
                    'No tienes borradores. Si sales de «Publicar» a medias y eliges «Guardar», aparece aquí durante 7 días.',
                    style: AppText.muted,
                  ),
                )
              : Column(
                  children: [
                    for (final d in items)
                      Builder(builder: (context) {
                        final typeId = d.draft.productTypeId;
                        final typeName = typeId == null
                            ? 'Sin tipo elegido'
                            : catalog.productTypes.where((t) => t.id == typeId).firstOrNull?.name ?? 'Producto';
                        final cover = d.draft.photos.isEmpty ? null : d.draft.photos.first;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.line, width: 1.2),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _continue(context, ref, d),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 56,
                                      height: 56,
                                      child: cover != null && localImageExists(cover)
                                          ? localImage(cover, fit: BoxFit.cover, cacheWidth: 200)
                                          : Container(
                                              color: AppColors.sand,
                                              child: const Icon(Icons.edit_note_rounded, color: AppColors.muted),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          d.draft.title.trim().isEmpty ? 'Sin título' : d.draft.title.trim(),
                                          style: AppText.bodyStrong,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(typeName, style: AppText.muted.copyWith(fontSize: 12)),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Paso ${d.step + 1} de 6 · se borra en ${d.daysLeft} día${d.daysLeft == 1 ? '' : 's'}',
                                          style: AppText.muted.copyWith(fontSize: 11.5, color: AppColors.honey),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Borrar',
                                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.muted),
                                    onPressed: () => _delete(context, ref, d),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
        ),
      ],
    );
  }
}
