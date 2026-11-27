import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/category_glyphs.dart';

/// Disputa tal como la ve moderación: ambas versiones, la línea de tiempo y el chat.
class DisputeItem {
  DisputeItem.fromJson(Map<String, dynamic> j)
      : id = '${j['id']}',
        reasonLabel = j['reason_label'] as String? ?? '',
        description = j['description'] as String? ?? '',
        response = j['response'] as String?,
        openedByName = (j['opened_by'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        openedByRole = (j['opened_by'] as Map<String, dynamic>?)?['role'] as String? ?? '',
        createdAt = DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
        operationId = '${(j['operation'] as Map<String, dynamic>?)?['id'] ?? ''}',
        operationStatus = '${(j['operation'] as Map<String, dynamic>?)?['status'] ?? ''}',
        listingTitle = (j['operation'] as Map<String, dynamic>?)?['listing_title'] as String? ?? '',
        total = double.tryParse('${(j['operation'] as Map<String, dynamic>?)?['total']}') ?? 0,
        buyerId = '${((j['operation'] as Map<String, dynamic>?)?['buyer'] as Map<String, dynamic>?)?['id']}',
        buyerName = ((j['operation'] as Map<String, dynamic>?)?['buyer'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        sellerName = ((j['operation'] as Map<String, dynamic>?)?['seller'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        events = (((j['operation'] as Map<String, dynamic>?)?['events'] as List<dynamic>?) ?? const [])
            .map((e) => e as Map<String, dynamic>)
            .toList(),
        messages = ((j['messages'] as List<dynamic>?) ?? const []).map((e) => e as Map<String, dynamic>).toList();

  final String id;
  final String reasonLabel;
  final String description;
  final String? response;
  final String openedByName;
  final String openedByRole; // buyer | seller
  final DateTime createdAt;
  final String operationId;
  final String operationStatus;
  final String listingTitle;
  final double total;
  final String buyerId;
  final String buyerName;
  final String sellerName;
  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> messages;

  String get openerRoleLabel => openedByRole == 'buyer' ? 'comprador' : 'vendedor';
  String get otherName => openedByRole == 'buyer' ? sellerName : buyerName;
}

final moderationDisputesProvider = FutureProvider.autoDispose<List<DisputeItem>>((ref) async {
  final r = await ref.watch(apiClientProvider).get('/moderation/disputes') as Map<String, dynamic>;
  return (r['data'] as List<dynamic>).map((e) => DisputeItem.fromJson(e as Map<String, dynamic>)).toList();
});

class DisputesTab extends ConsumerWidget {
  const DisputesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(moderationDisputesProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
      data: (items) => items.isEmpty
          ? const EmptyState(icon: Icons.handshake_outlined, title: 'Sin disputas', message: 'No hay disputas abiertas.')
          : RefreshIndicator(
              onRefresh: () => ref.refresh(moderationDisputesProvider.future),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                itemCount: items.length,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final d = items[i];
                  return Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        final resolved = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(builder: (_) => DisputeDetailScreen(dispute: d)),
                        );
                        if (resolved == true) ref.invalidate(moderationDisputesProvider);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const CategoryGlyph(value: 'flag', size: 28, color: AppColors.honey),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d.reasonLabel, style: AppText.title),
                                  const SizedBox(height: 2),
                                  Text('«${d.listingTitle}» · ${formatMoney(d.total)}', style: AppText.muted.copyWith(fontSize: 12.5)),
                                  Text('Abrió: ${d.openedByName} (${d.openerRoleLabel}) · ${formatDate(d.createdAt)}',
                                      style: AppText.muted.copyWith(fontSize: 12.5)),
                                  Text(d.response == null ? 'Sin respuesta de ${d.otherName}' : '${d.otherName} ya respondió',
                                      style: AppText.muted.copyWith(fontSize: 12.5, color: d.response == null ? AppColors.honey : AppColors.leaf)),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Todo lo necesario para decidir, y los tres botones de decisión.
class DisputeDetailScreen extends ConsumerStatefulWidget {
  const DisputeDetailScreen({super.key, required this.dispute});
  final DisputeItem dispute;

  @override
  ConsumerState<DisputeDetailScreen> createState() => _DisputeDetailScreenState();
}

class _DisputeDetailScreenState extends ConsumerState<DisputeDetailScreen> {
  bool _busy = false;

  Future<void> _decide(String decision, String title) async {
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _NoteSheet(title: title),
    );
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post('/moderation/disputes/${widget.dispute.id}/resolve', body: {
        'decision': decision,
        'note': note,
      });
      if (!mounted) return;
      showAgroSnack(context, 'Disputa resuelta. Avisamos a las dos partes.', emoji: '✅');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dispute;
    return Scaffold(
      appBar: AppBar(title: Text('Disputa · operación #${d.operationId}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          Text(d.reasonLabel, style: AppText.h2),
          const SizedBox(height: 4),
          Text('«${d.listingTitle}» · ${formatMoney(d.total)} · estado: ${d.operationStatus}', style: AppText.muted),
          const SizedBox(height: 14),
          _Version(title: '${d.openedByName} (${d.openerRoleLabel}) — abrió la disputa', text: d.description),
          _Version(title: '${d.otherName} — su versión', text: d.response ?? 'Todavía no responde.'),
          const SizedBox(height: 12),
          const Text('Línea de tiempo', style: AppText.h3),
          const SizedBox(height: 6),
          for (final e in d.events)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${e['status']}${(e['note'] ?? '').toString().isEmpty ? '' : ' — ${e['note']}'}'
                ' (${formatDate(DateTime.tryParse('${e['created_at']}')?.toLocal() ?? DateTime.now())})',
                style: AppText.bodyText.copyWith(fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
          Text('Chat (${d.messages.length} mensajes)', style: AppText.h3),
          const SizedBox(height: 6),
          if (d.messages.isEmpty) const Text('Sin mensajes.', style: AppText.muted),
          for (final m in d.messages)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '${'${m['sender_id']}' == d.buyerId ? d.buyerName : d.sellerName}: ',
                    style: AppText.bodyStrong.copyWith(fontSize: 13),
                  ),
                  TextSpan(
                    text: m['is_offer'] == true ? '[oferta]' : '${m['body'] ?? ''}',
                    style: AppText.bodyText.copyWith(fontSize: 13),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 20),
          const Text('Decisión', style: AppText.h3),
          const SizedBox(height: 8),
          AgroButton(
            label: 'A favor del comprador (cancelar)',
            tone: ButtonTone.lime,
            loading: _busy,
            onTap: _busy ? null : () => _decide('favor_comprador', 'A favor de ${d.buyerName}'),
          ),
          const SizedBox(height: 8),
          AgroButton(
            label: 'A favor del vendedor (completar)',
            tone: ButtonTone.lime,
            loading: _busy,
            onTap: _busy ? null : () => _decide('favor_vendedor', 'A favor de ${d.sellerName}'),
          ),
          const SizedBox(height: 8),
          AgroButton(
            label: 'Cerrar sin cambios (sigue la operación)',
            tone: ButtonTone.light,
            loading: _busy,
            onTap: _busy ? null : () => _decide('reanudar', 'Cerrar sin cambios'),
          ),
        ],
      ),
    );
  }
}

class _Version extends StatelessWidget {
  const _Version({required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.bodyStrong),
            const SizedBox(height: 4),
            Text(text, style: AppText.bodyText),
          ],
        ),
      );
}

/// Nota obligatoria de la decisión (les llega a las dos partes).
class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.title});
  final String title;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: AppText.h2),
            const SizedBox(height: 6),
            const Text('Explica la decisión. Se les enviará a las dos partes.', style: AppText.muted),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              maxLength: 800,
              minLines: 3,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Ej. El vendedor no mostró la guía de envío…'),
            ),
            const SizedBox(height: 8),
            AgroButton(
              label: 'Confirmar decisión',
              onTap: _text.text.trim().length >= 10 ? () => Navigator.pop(context, _text.text.trim()) : null,
            ),
          ],
        ),
      );
}
