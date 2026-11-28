import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/product_art.dart';
import '../../auth/application/auth_controller.dart';
import '../../verification/data/verification_repository.dart';
import '../../../shared/widgets/ask_text_dialog.dart';
import '../data/moderation_repository.dart';
import 'disputes_tab.dart';
import '../../featured/presentation/featured_sheets.dart';


/// Sección de moderación (solo cuentas con permiso de moderar; el backend lo exige igual).
class ModerationScreen extends ConsumerWidget {
  const ModerationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canDocs = ref.watch(authProvider)?.canReviewDocuments ?? false;
    return DefaultTabController(
      length: canDocs ? 5 : 4,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 4),
                child: Row(
                  children: [
                    CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Moderación', style: AppText.h1)),
                    ),
                  ],
                ),
              ),
              TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
                const Tab(text: 'Por revisar'),
                const Tab(text: 'Reportes'),
                const Tab(text: 'Disputas'),
                if (canDocs) const Tab(text: 'Vendedores'),
                const Tab(text: 'Destacados'),
              ]),
              Expanded(
                child: TabBarView(children: [
                  const _QueueTab(),
                  const _ReportsTab(),
                  const DisputesTab(),
                  if (canDocs) const _SellersTab(),
                  const FeaturedRequestsTab(),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _run(BuildContext context, Future<void> Function() action, VoidCallback onDone, String okMessage) async {
  try {
    await action();
    onDone();
    if (context.mounted) showAgroSnack(context, okMessage, emoji: '✅');
  } on ApiException catch (e) {
    if (context.mounted) showAgroSnack(context, e.message, emoji: '⚠️');
  }
}

class _QueueTab extends ConsumerWidget {
  const _QueueTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(moderationQueueProvider);
    final repo = ref.read(moderationRepositoryProvider);

    return queue.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
      data: (items) => items.isEmpty
          ? const EmptyState(
              icon: Icons.verified_outlined,
              title: 'Todo revisado',
              message: 'No hay publicaciones pendientes de revisión.',
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(moderationQueueProvider.future),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                itemCount: items.length,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final it = items[i];
                  return _Card(
                    // Vista previa completa; se puede aprobar o rechazar desde allí y la cola se refresca al volver.
                    onOpen: () async {
                      await context.push('/listing/${it.id}');
                      ref.invalidate(moderationQueueProvider);
                    },
                    leading: ProductArt(emoji: '📦', colorKey: '', imageUrl: it.coverUrl, radius: 14, emojiSize: 24),
                    title: it.title,
                    lines: [
                      '${formatMoney(it.price)} · ${it.seller}',
                      if (it.place.isNotEmpty) it.place,
                      if (it.openReports > 0) '🚩 ${it.openReports} reporte(s) abierto(s)',
                      if (it.pendingDocuments > 0)
                        '📄 ${it.pendingDocuments} documento(s): revísalos en la vista previa (se verifican al aprobar)',
                      'Toca para ver la vista previa',
                    ],
                    actions: [
                      Expanded(
                        child: AgroButton(
                          label: 'Rechazar',
                          tone: ButtonTone.light,
                          height: 44,
                          onTap: () async {
                            final reason = await askText(context,
                                title: 'Motivo del rechazo', hint: 'Se le muestra al vendedor');
                            if (reason == null || !context.mounted) return;
                            await _run(context, () => repo.reject(it.id, reason),
                                () => ref.invalidate(moderationQueueProvider), 'Publicación rechazada');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AgroButton(
                          label: 'Aprobar',
                          tone: ButtonTone.lime,
                          height: 44,
                          onTap: () => _run(context, () => repo.approve(it.id),
                              () => ref.invalidate(moderationQueueProvider), 'Publicación aprobada'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }
}

class _ReportsTab extends ConsumerWidget {
  const _ReportsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(moderationReportsProvider);
    final repo = ref.read(moderationRepositoryProvider);

    Future<void> resolve(ReportItem r, ReportAction action, {required bool askNote}) async {
      String? note;
      if (askNote) {
        note = await askText(context,
            title: action == ReportAction.hideListing ? 'Nota para el vendedor' : 'Nota',
            hint: 'Opcional', required: false);
        if (note == null || !context.mounted) return; // cancelado
      }
      await _run(context, () => repo.resolveReport(r.id, action, note: note),
          () => ref.invalidate(moderationReportsProvider), 'Reporte atendido');
    }

    return reports.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
      data: (items) => items.isEmpty
          ? const EmptyState(icon: Icons.flag_outlined, title: 'Sin reportes', message: 'No hay reportes abiertos.')
          : RefreshIndicator(
              onRefresh: () => ref.refresh(moderationReportsProvider.future),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                itemCount: items.length,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final r = items[i];
                  return _Card(
                    onOpen: r.listingId == null || r.listingStatus != 'publicada' ? null : () => context.push('/listing/${r.listingId}'),
                    leading: const Center(child: CategoryGlyph(value: 'flag', size: 30, color: AppColors.danger)),
                    title: r.reasonLabel,
                    lines: [
                      r.isUserReport ? 'Usuario: ${r.userName ?? ''}' : '«${r.listingTitle}» · ${r.seller}',
                      if (r.listingStatus.isNotEmpty && r.listingStatus != 'publicada') 'Estado: ${r.listingStatus}',
                      if (r.description != null && r.description!.isNotEmpty) 'Nota: ${r.description!}',
                      'Reportó: ${r.reporter}',
                      if (r.account != null && (r.account!.warnings > 0 || r.account!.suspendedUntil != null))
                        'Historial: ${r.account!.warnings} advertencia(s)'
                            '${r.account!.suspendedUntil != null ? ' · sancionada hasta ${formatDate(r.account!.suspendedUntil!)}' : ''}',
                    ],
                    actions: [
                      Expanded(
                        child: AgroButton(
                          label: 'Chat',
                          icon: Icons.chat_bubble_outline,
                          tone: ButtonTone.light,
                          height: 44,
                          onTap: () => context.push('/moderation/reports/${r.id}/thread'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AgroButton(
                          label: 'Descartar',
                          tone: ButtonTone.light,
                          height: 44,
                          onTap: () => resolve(r, ReportAction.dismiss, askNote: false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AgroButton(
                          label: 'Medidas',
                          tone: ButtonTone.lime,
                          height: 44,
                          onTap: () => _takeAction(context, ref, r),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }
}

/// Abre la hoja de medidas y aplica la elegida.
Future<void> _takeAction(BuildContext context, WidgetRef ref, ReportItem r) async {
  final choice = await showModalBottomSheet<_Decision>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ActionSheet(report: r),
  );
  if (choice == null || !context.mounted) return;
  if (choice.action == ReportAction.deleteAccount) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Eliminar la cuenta?'),
        content: Text('${r.account?.name ?? 'La cuenta'} no podrá volver a entrar y sus publicaciones se ocultarán. No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Volver')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Eliminar', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  await _run(
    context,
    () => ref.read(moderationRepositoryProvider).resolveReport(r.id, choice.action, note: choice.note, days: choice.days),
    () => ref.invalidate(moderationReportsProvider),
    switch (choice.action) {
      ReportAction.warn => 'Advertencia enviada',
      ReportAction.suspend => 'Cuenta sancionada ${choice.days} día(s)',
      ReportAction.deleteAccount => 'Cuenta eliminada',
      ReportAction.hideListing => 'Publicación ocultada',
      _ => 'Reporte atendido',
    },
  );
}

class _Decision {
  const _Decision(this.action, this.note, [this.days]);
  final ReportAction action;
  final String note;
  final int? days;
}

/// Medidas posibles para un reporte: advertir, sancionar N días, eliminar la cuenta u ocultar la publicación.
class _ActionSheet extends StatefulWidget {
  const _ActionSheet({required this.report});
  final ReportItem report;

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  static const _days = [1, 3, 7, 15, 30];
  final _note = TextEditingController();
  ReportAction? _action;
  int _daysPicked = 3;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final acc = r.account;
    final options = <(ReportAction, IconData, String, String)>[
      if (!r.isUserReport && r.listingStatus == 'publicada')
        (ReportAction.hideListing, Icons.visibility_off_outlined, 'Ocultar publicación', 'Solo la publicación; la cuenta sigue activa.'),
      if (acc != null && !acc.deleted) ...[
        (ReportAction.warn, Icons.report_gmailerrorred_outlined, 'Advertencia', 'Solo un aviso. Queda en su historial.'),
        (ReportAction.suspend, Icons.timer_outlined, 'Sancionar cuenta', 'Solo lectura y publicaciones ocultas por unos días.'),
        (ReportAction.deleteAccount, Icons.person_off_outlined, 'Eliminar cuenta', 'Baja definitiva.'),
      ],
    ];
    final needsNote = _action != null && _action != ReportAction.hideListing;
    final ready = _action != null && (!needsNote || _note.text.trim().length >= 5);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Medidas', style: AppText.h2),
            if (acc != null)
              Text('${acc.name} · ${acc.warnings} advertencia(s) previas', style: AppText.muted.copyWith(fontSize: 12.5)),
            const SizedBox(height: 12),
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _action = o.$1),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _action == o.$1
                            ? (o.$1 == ReportAction.deleteAccount ? AppColors.danger : AppColors.forest)
                            : AppColors.line,
                        width: 1.4,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(o.$2, color: o.$1 == ReportAction.deleteAccount ? AppColors.danger : AppColors.leaf),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(o.$3, style: AppText.bodyStrong),
                              Text(o.$4, style: AppText.muted.copyWith(fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_action == ReportAction.suspend) ...[
              const SizedBox(height: 4),
              Text('Duración', style: AppText.bodyStrong),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in _days)
                    ChoiceChip(
                      label: Text(d == 1 ? '1 día' : '$d días'),
                      selected: _daysPicked == d,
                      onSelected: (_) => setState(() => _daysPicked = d),
                    ),
                ],
              ),
            ],
            if (_action != null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 500,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: needsNote ? 'Motivo (se le envía a la cuenta)' : 'Nota para el vendedor (opcional)',
                ),
              ),
              Text('A quien reportó le avisamos de la medida tomada.', style: AppText.muted.copyWith(fontSize: 12)),
            ],
            const SizedBox(height: 12),
            AgroButton(
              label: 'Aplicar',
              tone: ButtonTone.lime,
              onTap: ready
                  ? () => Navigator.pop(
                        context,
                        _Decision(_action!, _note.text.trim(), _action == ReportAction.suspend ? _daysPicked : null),
                      )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SellersTab extends ConsumerWidget {
  const _SellersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingVerificationsProvider);
    final repo = ref.read(verificationRepositoryProvider);

    return pending.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
      data: (items) => items.isEmpty
          ? const EmptyState(
              icon: Icons.verified_user_outlined,
              title: 'Sin solicitudes',
              message: 'No hay vendedores esperando verificación.',
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(pendingVerificationsProvider.future),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                itemCount: items.length,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final v = items[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line, width: 1.2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.userName, style: AppText.title),
                        Text(v.userEmail, style: AppText.muted.copyWith(fontSize: 12.5)),
                        if (v.businessName != null && v.businessName!.isNotEmpty)
                          Text('Negocio: ${v.businessName}', style: AppText.muted.copyWith(fontSize: 12.5)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final d in v.documents)
                              ActionChip(
                                label: Text(d.label),
                                avatar: const Icon(Icons.image_outlined, size: 18),
                                onPressed: () => _showDoc(context, repo, v.id, d),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: AgroButton(
                              label: 'Rechazar',
                              tone: ButtonTone.light,
                              height: 44,
                              onTap: () async {
                                final reason = await askReasonWithPresets(
                                  context,
                                  title: '¿Por qué se rechaza?',
                                  presets: const [
                                    'La identificación no se lee bien',
                                    'La identificación está vencida',
                                    'El comprobante no corresponde a la actividad',
                                    'Los datos no coinciden con la cuenta',
                                    'Falta un documento',
                                  ],
                                );
                                if (reason == null || reason.isEmpty || !context.mounted) return;
                                await _run(context, () => repo.reject(v.id, reason),
                                    () => ref.invalidate(pendingVerificationsProvider), 'Solicitud rechazada');
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AgroButton(
                              label: 'Verificar',
                              tone: ButtonTone.lime,
                              height: 44,
                              onTap: () => _run(context, () => repo.approve(v.id),
                                  () => ref.invalidate(pendingVerificationsProvider), 'Vendedor verificado'),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }

  Future<void> _showDoc(BuildContext context, VerificationRepository repo, String reqId, VerificationDoc d) {
    return showDialog<void>(
      context: context,
      builder: (dialog) => Dialog(
        child: FutureBuilder(
          future: repo.documentBytes(reqId, d.id),
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError || snap.data == null) {
              return const Padding(padding: EdgeInsets.all(24), child: Text('No se pudo abrir el documento.'));
            }
            return InteractiveViewer(child: Image.memory(snap.data!, fit: BoxFit.contain));
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.leading, required this.title, required this.lines, required this.actions, this.onOpen});

  final Widget leading;
  final String title;
  final List<String> lines;
  final List<Widget> actions;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onOpen,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 56, height: 56, child: leading),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      for (final l in lines)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(l, style: AppText.muted.copyWith(fontSize: 12.5), maxLines: 3, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                  ),
                ),
                if (onOpen != null) const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(children: actions),
        ],
      ),
    );
  }
}
