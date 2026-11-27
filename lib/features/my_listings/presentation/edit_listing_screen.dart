import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/utils/document_picker.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../data/my_listings_repository.dart';

/// Edición de una publicación propia: título, descripción, precio, cantidad, negociable y documentos.
/// Cambiar el título o la descripción de una publicada la regresa a revisión.
class EditListingScreen extends ConsumerStatefulWidget {
  const EditListingScreen({super.key, required this.listing});

  final MyListing listing;

  @override
  ConsumerState<EditListingScreen> createState() => _EditListingScreenState();
}

class _EditListingScreenState extends ConsumerState<EditListingScreen> {
  late final _title = TextEditingController(text: widget.listing.title);
  late final _description = TextEditingController(text: widget.listing.description);
  late final _price = TextEditingController(text: _num(widget.listing.price));
  late final _quantity = TextEditingController(text: _num(widget.listing.quantity));
  late bool _negotiable = widget.listing.negotiable;
  bool _saving = false;
  late List<MyListingDoc> _docs = [...widget.listing.documents];
  bool _uploading = false;

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final price = double.tryParse(_price.text.replaceAll(',', '.').trim());
    final quantity = double.tryParse(_quantity.text.replaceAll(',', '.').trim());
    if (title.length < 3) return showAgroSnack(context, 'Escribe un título', emoji: '⚠️');
    if (price == null || price < 0) return showAgroSnack(context, 'Precio no válido', emoji: '⚠️');
    if (quantity == null || quantity <= 0) return showAgroSnack(context, 'Cantidad no válida', emoji: '⚠️');

    final mainChanged = title != widget.listing.title.trim() ||
        _description.text.trim() != widget.listing.description.trim();
    if (mainChanged && widget.listing.isPublic) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('¿Mandar a revisión?'),
          content: const Text(
            'Cambiaste el título o la descripción. La publicación se ocultará hasta que un moderador '
            'apruebe los cambios.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Guardar y mandar')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      final sentToReview = await ref.read(myListingsRepositoryProvider).update(
            widget.listing.id,
            title: title,
            description: _description.text.trim(),
            price: price,
            quantity: quantity,
            negotiable: _negotiable,
          );
      if (!mounted) return;
      showAgroSnack(
        context,
        sentToReview ? 'Cambios guardados: un moderador los revisará' : 'Cambios guardados',
        emoji: '✅',
      );
      context.pop();
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addDocument() async {
    final doc = await pickListingDocument(context);
    if (doc == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final saved = await ref.read(myListingsRepositoryProvider).uploadDocument(widget.listing.id, doc);
      if (!mounted) return;
      setState(() => _docs = [..._docs, saved]);
      ref.invalidate(myListingsProvider);
      showAgroSnack(context, 'Documento subido: queda pendiente de revisión', emoji: '📄');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteDocument(MyListingDoc d) async {
    try {
      await ref.read(myListingsRepositoryProvider).deleteDocument(widget.listing.id, d.id);
      if (!mounted) return;
      setState(() => _docs = _docs.where((x) => x.id != d.id).toList());
      ref.invalidate(myListingsProvider);
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(
              children: [
                CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Editar publicación', style: AppText.h1)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            AgroTextField(label: 'Título', controller: _title),
            const SizedBox(height: 14),
            AgroTextField(label: 'Descripción', controller: _description, maxLines: 4),
            if (widget.listing.isPublic) ...[
              const SizedBox(height: 6),
              Text(
                'Si cambias el título o la descripción, la publicación vuelve a revisión.',
                style: AppText.muted.copyWith(fontSize: 11.5),
              ),
            ],
            const SizedBox(height: 14),
            AgroTextField(
              label: 'Precio',
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              suffixText: 'MXN',
            ),
            const SizedBox(height: 14),
            AgroTextField(
              label: 'Cantidad',
              controller: _quantity,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              suffixText: widget.listing.unit,
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Precio negociable'),
              value: _negotiable,
              onChanged: (v) => setState(() => _negotiable = v),
            ),
            const SizedBox(height: 14),
            AgroButton(label: 'Guardar cambios', icon: Icons.check_rounded, loading: _saving, onTap: _save),
            const SizedBox(height: 28),
            const Text('DOCUMENTACIÓN (OPCIONAL)', style: AppText.overline),
            const SizedBox(height: 10),
            for (final d in _docs)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line, width: 1.2),
                ),
                child: Row(
                  children: [
                    Icon(
                      d.name.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                      color: AppColors.sky,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(d.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    StatusPill(
                      label: d.statusLabel,
                      color: d.status == 'verified'
                          ? AppColors.success
                          : (d.status == 'pendiente' ? AppColors.honey : AppColors.danger),
                    ),
                    if (d.url != null)
                      IconButton(
                        tooltip: 'Abrir',
                        icon: const Icon(Icons.open_in_new_rounded, size: 20, color: AppColors.forest),
                        onPressed: () => openDocumentUrl(context, d.url!),
                      ),
                    IconButton(
                      tooltip: 'Quitar',
                      icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
                      onPressed: () => _deleteDocument(d),
                    ),
                  ],
                ),
              ),
            AgroButton(
              label: _docs.length >= 5 ? 'Máximo 5 documentos' : 'Subir documento',
              icon: Icons.upload_file_rounded,
              tone: ButtonTone.light,
              loading: _uploading,
              onTap: _docs.length >= 5 ? null : _addDocument,
            ),
            const SizedBox(height: 8),
            Text(
              'PDF o imagen, hasta 10 MB. Queda "Pendiente" hasta que un verificador lo revise.',
              style: AppText.muted.copyWith(fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}
