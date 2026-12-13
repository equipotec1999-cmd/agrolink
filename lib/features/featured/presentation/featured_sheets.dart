import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/ask_text_dialog.dart';
import '../data/featured_repository.dart';

/// Etiqueta «Destacado» para tarjetas y perfiles.
class FeaturedTag extends StatelessWidget {
  const FeaturedTag({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 9, vertical: small ? 3 : 4),
      decoration: BoxDecoration(color: AppColors.honey, borderRadius: BorderRadius.circular(100)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: small ? 12 : 14, color: AppColors.ink),
          const SizedBox(width: 3),
          Text('Destacado', style: AppText.label.copyWith(color: AppColors.ink, fontSize: small ? 10.5 : 12)),
        ],
      ),
    );
  }
}

/// Moderación: ¿cuántos días destacar? Devuelve los días, 0 para quitar el destacado o null.
Future<int?> askFeatureDays(BuildContext context, {required String title, bool canRemove = false}) {
  return showDialog<int>(
    context: context,
    builder: (dialog) {
      final custom = TextEditingController();
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('¿Por cuántos días? Si ya estaba destacado, se suman al tiempo que le quedaba.'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in const [1, 3, 7, 15, 30])
                  ActionChip(
                    label: Text(d == 1 ? '1 día' : '$d días'),
                    onPressed: () => Navigator.of(dialog).pop(d),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: custom,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Otro número de días (1 a 60)'),
              onSubmitted: (v) {
                final n = int.tryParse(v.trim());
                if (n != null && n >= 1 && n <= FeaturedPricing.maxDays) Navigator.of(dialog).pop(n);
              },
            ),
          ],
        ),
        actions: [
          if (canRemove) TextButton(onPressed: () => Navigator.of(dialog).pop(0), child: const Text('Quitar destacado')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              final n = int.tryParse(custom.text.trim());
              if (n != null && n >= 1 && n <= FeaturedPricing.maxDays) Navigator.of(dialog).pop(n);
            },
            child: const Text('Destacar'),
          ),
        ],
      );
    },
  );
}

/// Usuario: pagar para destacar una publicación propia (listingId) o su perfil (listingId null).
/// Solo se abre cuando la API habilitó la venta de destacados.
Future<void> showFeatureOfferSheet(BuildContext context, {String? listingId, String? listingTitle}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(21))),
    builder: (sheet) => _FeatureOfferSheet(listingId: listingId, listingTitle: listingTitle),
  );
}

class _FeatureOfferSheet extends ConsumerStatefulWidget {
  const _FeatureOfferSheet({this.listingId, this.listingTitle});

  final String? listingId;
  final String? listingTitle;

  @override
  ConsumerState<_FeatureOfferSheet> createState() => _FeatureOfferSheetState();
}

class _FeatureOfferSheetState extends ConsumerState<_FeatureOfferSheet> {
  int _days = 3;
  bool _sending = false;

  /// Pide el destacado y lo paga en la app en un solo paso. El destacado queda activo en
  /// cuanto moderación ve el pago (ya no hay que esperar a que alguien escriba por el cobro).
  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await ref.read(featuredRepositoryProvider).requestAndPay(days: _days, listingId: widget.listingId);
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      await showDialog<void>(
        context: nav.context,
        builder: (dialog) => AlertDialog(
          title: const Text('Destacado pagado'),
          content: Text(
            'Pagaste \$${FeaturedPricing.total(_days)} MXN por $_days día${_days == 1 ? '' : 's'}.\n\n'
            'Tu destacado se activa en cuanto se confirme el pago. Esto no afecta los '
            '«Tops de la semana», que se ganan por mérito propio.',
          ),
          actions: [TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Entendido'))],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = FeaturedPricing.total(_days);
    final savings = FeaturedPricing.savings(_days);
    final isProfile = widget.listingId == null;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.star_rounded, color: AppColors.honey),
                const SizedBox(width: 8),
                Expanded(child: Text(isProfile ? 'Destacar mi perfil' : 'Destacar publicación', style: AppText.h3)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isProfile
                  ? 'Tu perfil sale primero cuando buscan vendedores.'
                  : '«${widget.listingTitle ?? 'Tu publicación'}» sale primero en el inicio y en las búsquedas.',
              style: AppText.muted,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Text('Días', style: AppText.title),
                const Spacer(),
                IconButton(
                  onPressed: _days > 1 ? () => setState(() => _days--) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                SizedBox(width: 36, child: Text('$_days', textAlign: TextAlign.center, style: AppText.h3)),
                IconButton(
                  onPressed: _days < FeaturedPricing.maxDays ? () => setState(() => _days++) : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Primer día \$${FeaturedPricing.firstDay}; cada día extra cuesta \$1 menos, sin bajar de \$${FeaturedPricing.minDay}.',
                    style: AppText.muted.copyWith(fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('\$$total', style: AppText.price.copyWith(fontSize: 30)),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text('MXN', style: AppText.muted),
                      ),
                      const Spacer(),
                      if (savings > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text('Ahorras \$$savings', style: AppText.label.copyWith(color: AppColors.success)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AgroButton(
              label: 'Solicitar destacado',
              icon: Icons.star_rounded,
              tone: ButtonTone.lime,
              loading: _sending,
              onTap: _sending ? null : _send,
            ),
            const SizedBox(height: 6),
            Text(
              'Se activa cuando moderación confirme tu pago.',
              style: AppText.muted.copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pestaña de moderación: solicitudes de destacado pagado pendientes.
class FeaturedRequestsTab extends ConsumerWidget {
  const FeaturedRequestsTab({super.key});

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action, String done) async {
    try {
      await action();
      ref.invalidate(featuredRequestsProvider);
      if (context.mounted) showAgroSnack(context, done, emoji: '✅');
    } on ApiException catch (e) {
      if (context.mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(featuredRequestsProvider);
    final repo = ref.read(featuredRepositoryProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(featuredRequestsProvider.future),
      child: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [
          EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: e is ApiException ? e.message : '$e'),
        ]),
        data: (list) => list.isEmpty
            ? ListView(children: const [
                EmptyState(
                  icon: Icons.star_outline_rounded,
                  title: 'Sin solicitudes',
                  message: 'Aquí llegan los destacados pagados por confirmar. Mientras la venta esté apagada solo destacas tú desde cada publicación o perfil.',
                ),
              ])
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                itemCount: list.length,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final r = list[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.isProfile ? 'Perfil de ${r.userName ?? 'usuario'}' : '«${r.listingTitle ?? 'Publicación'}»',
                          style: AppText.title,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${r.days} día${r.days == 1 ? '' : 's'} · \$${r.amount.toStringAsFixed(0)} MXN · ${r.userName ?? ''}',
                          style: AppText.muted,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _run(context, ref, () => repo.activate(r.id), 'Destacado activado'),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: const Text('Pago recibido: activar'),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                final reason = await askText(context, title: 'Motivo del rechazo', hint: 'Ej. no se recibió el pago');
                                if (reason == null || reason.trim().isEmpty || !context.mounted) return;
                                await _run(context, ref, () => repo.reject(r.id, reason.trim()), 'Solicitud rechazada');
                              },
                              child: const Text('Rechazar'),
                            ),
                            TextButton(
                              onPressed: () => context.push(
                                r.isProfile ? '/users/${r.userId}' : '/listing/${r.listingId}',
                              ),
                              child: const Text('Ver'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
