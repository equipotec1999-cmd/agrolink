import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/product_art.dart';
import '../data/operations_repository.dart';
import '../domain/operation.dart';

/// Seguimiento de una operación: resumen, línea de tiempo y el siguiente paso según mi rol.
class OperationDetailScreen extends ConsumerStatefulWidget {
  const OperationDetailScreen({super.key, required this.operationId});
  final String operationId;

  @override
  ConsumerState<OperationDetailScreen> createState() => _OperationDetailScreenState();
}

class _OperationDetailScreenState extends ConsumerState<OperationDetailScreen> {
  bool _busy = false;

  Color _color(OperationStatus s) => switch (s) {
        OperationStatus.cancelled || OperationStatus.dispute => AppColors.danger,
        OperationStatus.completed || OperationStatus.confirmed => AppColors.success,
        _ => AppColors.sky,
      };

  /// Texto del botón según quién soy y a qué estado pasa.
  String _label(Operation o, OperationStatus to) {
    final buyer = o.role == OperationRole.buyer;
    return switch (to) {
      OperationStatus.pendingPayment => 'Ya pagué',
      OperationStatus.paid => 'Confirmar pago recibido',
      OperationStatus.preparingDelivery => 'Estoy preparando la entrega',
      OperationStatus.inTransit => 'Marcar en camino',
      OperationStatus.delivered => 'Marcar como entregado',
      OperationStatus.completed => 'Ya lo recibí',
      OperationStatus.cancelled => buyer ? 'Cancelar compra' : 'Cancelar venta',
      _ => to.label,
    };
  }

  /// Qué sigue, en una línea.
  String _hint(Operation o) {
    if (o.frozen) return '';
    final buyer = o.role == OperationRole.buyer;

    // Con pago retenido el camino es otro: no se cierra con «ya lo recibí», se cierra
    // cuando los dos escriben el código del otro.
    if (o.escrow) {
      if (o.iConfirmed) {
        return buyer
            ? 'Ya escribiste el código del vendedor. Falta que él escriba el tuyo para que cobre.'
            : 'Ya escribiste el código del comprador. Falta que él escriba el tuyo.';
      }
      return buyer
          ? 'Tu pago está retenido. Al recibir el producto, dale tu código al vendedor y escribe el de él.'
          : 'El comprador ya pagó y AgroLink retiene el dinero. Al entregar, intercambien códigos para cobrar.';
    }

    return switch (o.status) {
      OperationStatus.offerAccepted =>
        buyer ? 'Acuerda el pago con el vendedor y avisa cuando lo hagas.' : 'Esperando el pago del comprador. Si te paga al entregar, usa su PIN.',
      OperationStatus.pendingPayment => buyer ? 'El vendedor debe confirmar que recibió tu pago.' : '',
      OperationStatus.paid || OperationStatus.preparingDelivery || OperationStatus.inTransit => buyer
          ? 'Cuando tengas el producto, dale tu PIN al vendedor.'
          : 'Al entregar, pide al comprador su PIN de 4 dígitos.',
      OperationStatus.delivered => buyer ? '' : 'Esperando que el comprador confirme la recepción.',
      OperationStatus.completed => 'Entrega confirmada. Operación cerrada.',
      OperationStatus.cancelled => 'Esta operación se canceló.',
      _ => '',
    };
  }

  String _msg(Object e) => e is ApiException ? e.message : '$e';

  /// Pide el motivo de la cancelación (obligatorio en el servidor).
  Future<String?> _askReason(Operation o) {
    final buyer = o.role == OperationRole.buyer;
    final presets = buyer
        ? const ['Ya no lo necesito', 'Encontré otra opción', 'El vendedor no responde', 'Cambió el precio o la cantidad']
        : const ['Ya no tengo el producto', 'El comprador no pagó', 'El comprador no responde', 'No puedo entregar a tiempo'];
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _CancelSheet(
        title: buyer ? 'Cancelar compra' : 'Cancelar venta',
        warning: o.status == OperationStatus.paid || o.status == OperationStatus.preparingDelivery
            ? 'Ya confirmaste el pago: al cancelar debes devolver el dinero al comprador.'
            : 'Se avisará a ${o.counterpart}. No se puede deshacer.',
        presets: presets,
      ),
    );
  }

  Future<void> _go(Operation o, OperationStatus to) async {
    String? reason;
    if (to == OperationStatus.cancelled) {
      reason = await _askReason(o);
      if (reason == null) return;
    }
    if (to == OperationStatus.completed && o.role == OperationRole.buyer) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¿Ya tienes el producto?'),
          content: const Text('Confirma solo si ya lo recibiste completo. Se cerrará la operación. '
              'Si el vendedor está contigo, mejor dale tu PIN.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Todavía no')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sí, lo recibí')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).transition(o.id, to, reason: reason);
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'Listo: ${to.label.toLowerCase()}');
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _refresh(String id) {
    ref.invalidate(operationDetailProvider(id));
    ref.invalidate(operationsProvider);
  }

  /// Vendedor: escribe el PIN del comprador para confirmar la entrega.
  Future<void> _deliver(Operation o) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _PinSheet(operation: o),
    );
    if (done == true) {
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'Entrega confirmada');
    }
  }

  /// Comprador: genera otro PIN (si lo compartió antes de tiempo o se bloqueó).
  Future<void> _newPin(Operation o) async {
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).regeneratePin(o.id);
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'PIN nuevo generado');
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Comprador: paga. El dinero queda retenido hasta que los dos confirmen la entrega.
  Future<void> _pay(Operation o) async {
    final method = await showModalBottomSheet<PaymentMethod>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _PaySheet(operation: o),
    );
    if (method == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).pay(o.id, method);
      _refresh(o.id);
      if (mounted) {
        showAgroSnack(
          context,
          method == PaymentMethod.cashOnDelivery
              ? 'Listo: le pagarás al vendedor al recibir'
              : 'Pago retenido. Se le entrega al vendedor al confirmar la entrega.',
          emoji: '🔒',
        );
      }
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Escribe el código del otro. Con el segundo código se cierra y se libera el pago.
  Future<void> _confirm(Operation o) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _PinSheet(operation: o),
    );
    if (done == true) {
      _refresh(o.id);
      if (mounted) {
        showAgroSnack(
          context,
          o.otherConfirmed ? '¡Listo! El pago se liberó al vendedor.' : 'Confirmado. Falta el código del otro.',
        );
      }
    }
  }

  /// Vendedor: genera otro código de cobro.
  Future<void> _newCollectionCode(Operation o) async {
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).regenerateCollectionCode(o.id);
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'Código de cobro nuevo');
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Abrir una disputa: motivo + qué pasó. La operación se congela hasta que decida moderación.
  Future<void> _openDispute(Operation o) async {
    final result = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _DisputeSheet(operation: o),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).openDispute(o.id, result.$1, result.$2);
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'Disputa abierta. Moderación la revisará.', emoji: '🚩');
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// La otra parte da su versión.
  Future<void> _replyDispute(Operation o) async {
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _DisputeReplySheet(),
    );
    if (text == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(operationsRepositoryProvider).replyDispute(o.id, text);
      _refresh(o.id);
      if (mounted) showAgroSnack(context, 'Enviamos tu versión a moderación');
    } catch (e) {
      if (mounted) showAgroSnack(context, _msg(e), emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate(Operation o) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ReviewSheet(operation: o),
    );
    if (done == true) {
      ref.invalidate(operationDetailProvider(o.id));
      ref.invalidate(operationsProvider);
      if (mounted) showAgroSnack(context, 'Gracias por tu calificación');
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(operationDetailProvider(widget.operationId));
    return Scaffold(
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
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Operación #${widget.operationId}', style: AppText.h1)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
                data: (o) => RefreshIndicator(
                  onRefresh: () => ref.refresh(operationDetailProvider(widget.operationId).future),
                  child: _body(o),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(Operation o) {
    final qty = o.quantity.toStringAsFixed(o.quantity == o.quantity.roundToDouble() ? 0 : 2);
    final who = o.role == OperationRole.buyer ? 'Vendedor' : 'Comprador';
    final cancel = o.canCancel ? OperationStatus.cancelled : null;
    final forward = o.actions.where((a) {
      if (a == OperationStatus.cancelled) return false;
      // El botón «Pagar» ya cubre avisar del pago (incluye la opción de pagar en efectivo),
      // así que no se muestran los dos a la vez.
      if (a == OperationStatus.pendingPayment && o.canPay) return false;
      // Con dinero retenido, «ya lo recibí» no cierra: se cierra con los dos códigos.
      if (a == OperationStatus.completed && o.escrow) return false;
      return true;
    }).toList();
    final hint = _hint(o);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.line, width: 1.2),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: ProductArt(emoji: '📦', colorKey: '', imageUrl: o.coverUrl, radius: 18, emojiSize: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.listingTitle, style: AppText.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text('$who: ${o.counterpart}', style: AppText.muted.copyWith(fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('$qty ${o.unit} · ${formatMoney(o.payable)}', style: AppText.bodyStrong),
                    if (o.sellerDelivery && o.deliveryCost > 0)
                      Text(
                        'Incluye ${formatMoney(o.deliveryCost)} de entrega del vendedor',
                        style: AppText.muted.copyWith(fontSize: 11),
                      ),
                    const SizedBox(height: 6),
                    StatusPill(label: o.status.label, color: _color(o.status)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (o.dispute != null) ...[
          _DisputeCard(dispute: o.dispute!, busy: _busy, onReply: () => _replyDispute(o)),
          const SizedBox(height: 12),
        ],
        // Pago digital: el desglose con la comisión y en qué va el dinero.
        if (o.payment != null) ...[
          _PaymentCard(operation: o, payment: o.payment!),
          const SizedBox(height: 12),
        ] else if (o.canPay && o.paymentQuote != null) ...[
          _QuoteCard(quote: o.paymentQuote!),
          const SizedBox(height: 10),
          AgroButton(
            label: 'Pagar ${formatMoney(o.paymentQuote!.total)}',
            icon: Icons.lock_outline_rounded,
            tone: ButtonTone.lime,
            onTap: _busy ? null : () => _pay(o),
          ),
          const SizedBox(height: 12),
        ],
        // Con dinero retenido cada quien dicta su código y escribe el del otro.
        if (o.deliveryPin != null) ...[
          _PinCard(
            pin: o.deliveryPin!,
            locked: o.pinLocked,
            busy: _busy,
            onRegenerate: () => _newPin(o),
            title: o.escrow ? 'TU CÓDIGO (dícatelo al vendedor)' : 'TU PIN DE ENTREGA',
          ),
          const SizedBox(height: 12),
        ],
        if (o.collectionCode != null) ...[
          _PinCard(
            pin: o.collectionCode!,
            locked: o.collectionCodeLocked,
            busy: _busy,
            onRegenerate: () => _newCollectionCode(o),
            title: 'TU CÓDIGO DE COBRO (dícatelo al comprador)',
          ),
          const SizedBox(height: 12),
        ],
        if (o.escrow) ...[
          _EscrowSteps(operation: o),
          const SizedBox(height: 10),
        ],
        if (o.canConfirm) ...[
          AgroButton(
            label: o.role == OperationRole.seller
                ? 'Escribir el código del comprador'
                : 'Escribir el código del vendedor',
            icon: Icons.pin_outlined,
            tone: ButtonTone.lime,
            onTap: _busy ? null : () => _confirm(o),
          ),
          const SizedBox(height: 8),
        ] else if (o.canDeliver && !o.escrow) ...[
          AgroButton(
            label: 'Confirmar entrega con PIN',
            icon: Icons.pin_outlined,
            tone: ButtonTone.lime,
            onTap: _busy ? null : () => _deliver(o),
          ),
          const SizedBox(height: 8),
        ],
        if (o.status == OperationStatus.cancelled && (o.cancelReason ?? '').isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text('Motivo de cancelación: ${o.cancelReason}', style: AppText.bodyText),
          ),
          const SizedBox(height: 8),
        ],
        if (hint.isNotEmpty && (forward.isNotEmpty || o.canDeliver)) ...[
          Text(hint, style: AppText.muted.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
        ],
        if (forward.isNotEmpty)
          for (final to in forward) ...[
            AgroButton(
              label: _label(o, to),
              tone: to == OperationStatus.completed ? ButtonTone.light : ButtonTone.lime,
              loading: _busy,
              onTap: _busy ? null : () => _go(o, to),
            ),
            const SizedBox(height: 8),
          ]
        else if (hint.isNotEmpty && !o.canDeliver)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)),
            child: Text(hint, style: AppText.bodyText),
          ),
        if (o.canReview) ...[
          const SizedBox(height: 8),
          AgroButton(label: 'Calificar a ${o.counterpart}', icon: Icons.star_rounded, onTap: () => _rate(o)),
        ] else if (o.reviewed) ...[
          const SizedBox(height: 8),
          Text('Ya calificaste esta operación.', style: AppText.muted),
        ],
        const SizedBox(height: 8),
        AgroButton(
          label: 'Abrir conversación',
          tone: ButtonTone.light,
          icon: Icons.chat_bubble_outline_rounded,
          onTap: () => context.push('/chat/${o.conversationId}'),
        ),
        if (cancel != null)
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => _go(o, cancel),
              child: Text(_label(o, cancel), style: AppText.bodyText.copyWith(color: AppColors.danger)),
            ),
          ),
        if (o.canDispute)
          Center(
            child: TextButton.icon(
              onPressed: _busy ? null : () => _openDispute(o),
              icon: const CategoryGlyph(value: 'flag', size: 16, color: AppColors.honey),
              label: Text('Tengo un problema con esta operación', style: AppText.bodyText.copyWith(color: AppColors.honey)),
            ),
          ),
        const SizedBox(height: 16),
        Text('Seguimiento', style: AppText.h3),
        const SizedBox(height: 8),
        for (final e in o.events.reversed) _EventRow(event: e, color: _color(e.status)),
      ],
    );
  }
}

/// Código de 4 dígitos que uno dicta y el otro escribe (como el de DiDi). El comprador ve su
/// PIN de entrega y el vendedor su código de cobro; con pago retenido hacen falta los dos.
class _PinCard extends StatelessWidget {
  const _PinCard({
    required this.pin,
    required this.locked,
    required this.busy,
    required this.onRegenerate,
    this.title = 'TU PIN DE ENTREGA',
  });
  final String pin;
  final bool locked;
  final bool busy;
  final VoidCallback onRegenerate;
  final String title;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: locked ? AppColors.danger : AppColors.forest, width: 1.4),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const CategoryGlyph(value: 'lock', size: 18, color: AppColors.leaf),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: AppText.overline)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final d in pin.split(''))
                  Container(
                    width: 52,
                    height: 62,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(d, style: AppText.h1.copyWith(fontSize: 30, letterSpacing: 0)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              locked
                  ? 'Se falló varias veces y el código se bloqueó. Genera uno nuevo.'
                  : 'Dilo solo cuando ya estén frente a frente con el producto. No lo compartas antes.',
              textAlign: TextAlign.center,
              style: AppText.muted.copyWith(fontSize: 12, color: locked ? AppColors.danger : null),
            ),
            TextButton.icon(
              onPressed: busy ? null : onRegenerate,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Generar código nuevo'),
            ),
          ],
        ),
      );
}

/// Captura del código del OTRO: el vendedor escribe el PIN del comprador y el comprador
/// escribe el código de cobro del vendedor.
class _PinSheet extends ConsumerStatefulWidget {
  const _PinSheet({required this.operation});
  final Operation operation;

  @override
  ConsumerState<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends ConsumerState<_PinSheet> {
  final _pin = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final repo = ref.read(operationsRepositoryProvider);
      // Con pago retenido la ruta es /confirm (sirve para los dos lados); sin pago, la de siempre.
      if (widget.operation.escrow) {
        await repo.confirmCode(widget.operation.id, _pin.text);
      } else {
        await repo.deliver(widget.operation.id, _pin.text);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is ApiException ? e.message : '$e');
        _pin.clear();
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _pin.text.length == 4;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Confirmar entrega', style: AppText.h2),
          const SizedBox(height: 6),
          Text(
            widget.operation.escrow
                ? 'Pide a ${widget.operation.counterpart} su código de 4 dígitos. Cuando los dos '
                    'hayan escrito el código del otro, el pago se le entrega al vendedor.'
                : 'Pide a ${widget.operation.counterpart} su PIN de 4 dígitos y escríbelo aquí.',
            style: AppText.muted,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 4,
            obscureText: false,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppText.h1.copyWith(fontSize: 34, letterSpacing: 18),
            decoration: const InputDecoration(hintText: '••••', counterText: ''),
            onChanged: (v) {
              setState(() {});
              if (v.length == 4 && !_sending) _send();
            },
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: AppText.muted.copyWith(color: AppColors.danger)),
            ),
          const SizedBox(height: 16),
          AgroButton(
            label: 'Confirmar entrega',
            icon: Icons.check_rounded,
            tone: ButtonTone.lime,
            loading: _sending,
            onTap: ready && !_sending ? _send : null,
          ),
        ],
      ),
    );
  }
}

/// Motivo de cancelación: opciones rápidas o texto libre.
class _CancelSheet extends StatefulWidget {
  const _CancelSheet({required this.title, required this.warning, required this.presets});
  final String title;
  final String warning;
  final List<String> presets;

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  final _other = TextEditingController();
  String? _picked;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  String get _reason => (_picked ?? _other.text).trim();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: AppText.h2),
              const SizedBox(height: 6),
              Text(widget.warning, style: AppText.muted),
              const SizedBox(height: 14),
              Text('¿Por qué cancelas?', style: AppText.bodyStrong),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in widget.presets)
                    ChoiceChip(
                      label: Text(p),
                      selected: _picked == p,
                      onSelected: (on) => setState(() {
                        _picked = on ? p : null;
                        if (on) _other.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _other,
                maxLength: 200,
                decoration: const InputDecoration(hintText: 'Otro motivo'),
                onChanged: (_) => setState(() => _picked = null),
              ),
              const SizedBox(height: 8),
              AgroButton(
                label: 'Cancelar operación',
                icon: Icons.close_rounded,
                onTap: _reason.length >= 3 ? () => Navigator.pop(context, _reason) : null,
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
              ),
            ],
          ),
        ),
      );
}

/// Estado de la disputa: qué se reclamó, la respuesta y la decisión de moderación.
class _DisputeCard extends StatelessWidget {
  const _DisputeCard({required this.dispute, required this.busy, required this.onReply});
  final Dispute dispute;
  final bool busy;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final d = dispute;
    final color = d.open ? AppColors.honey : AppColors.leaf;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryGlyph(value: d.open ? 'flag' : 'shield', size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(d.open ? 'Disputa abierta' : 'Disputa resuelta', style: AppText.title.copyWith(color: color)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(d.reasonLabel, style: AppText.bodyStrong),
          const SizedBox(height: 4),
          Text('${d.openedByMe ? 'Tú' : 'La otra parte'}: ${d.description}', style: AppText.bodyText),
          if (d.response != null) ...[
            const SizedBox(height: 8),
            Text('${d.openedByMe ? 'La otra parte' : 'Tú'}: ${d.response}', style: AppText.bodyText),
          ],
          const SizedBox(height: 10),
          if (d.open) ...[
            Text(
              d.response == null && d.openedByMe
                  ? 'Esperando la versión de la otra parte. La operación está en pausa hasta que moderación decida.'
                  : 'La operación está en pausa hasta que moderación decida. Te avisaremos.',
              style: AppText.muted.copyWith(fontSize: 12),
            ),
            if (d.canReply) ...[
              const SizedBox(height: 10),
              AgroButton(label: 'Dar mi versión', icon: Icons.edit_note_rounded, tone: ButtonTone.lime, loading: busy, onTap: busy ? null : onReply),
            ],
          ] else ...[
            Text(d.decisionLabel, style: AppText.bodyStrong),
            if ((d.resolutionNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Nota de moderación: ${d.resolutionNote}', style: AppText.bodyText),
            ],
          ],
        ],
      ),
    );
  }
}

/// Hoja para abrir la disputa: motivo y descripción (mínimo 15 caracteres).
class _DisputeSheet extends StatefulWidget {
  const _DisputeSheet({required this.operation});
  final Operation operation;

  @override
  State<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends State<_DisputeSheet> {
  final _text = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _ready => _reason != null && _text.text.trim().length >= 15;

  @override
  Widget build(BuildContext context) {
    final buyer = widget.operation.role == OperationRole.buyer;
    // Cada lado ve primero los motivos que le tocan.
    final reasons = disputeReasons.entries
        .where((e) => buyer ? e.key != 'pago_no_recibido' : !{'no_llego', 'producto_distinto', 'cantidad_incompleta', 'producto_danado'}.contains(e.key))
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Abrir una disputa', style: AppText.h2),
            const SizedBox(height: 6),
            Text(
              'Úsala si no se pusieron de acuerdo con ${widget.operation.counterpart}. La operación queda en pausa, '
              'la otra parte da su versión y moderación revisa el chat para decidir. Solo se puede abrir una vez.',
              style: AppText.muted,
            ),
            const SizedBox(height: 14),
            Text('¿Qué pasó?', style: AppText.bodyStrong),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in reasons)
                  ChoiceChip(
                    label: Text(r.value),
                    selected: _reason == r.key,
                    onSelected: (on) => setState(() => _reason = on ? r.key : null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              maxLength: 1500,
              minLines: 3,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Cuenta con detalle: fechas, cómo se pagó, qué llegó y qué no…',
              ),
            ),
            const SizedBox(height: 8),
            AgroButton(
              label: 'Abrir disputa',
              icon: Icons.flag_outlined,
              onTap: _ready ? () => Navigator.pop(context, (_reason!, _text.text.trim())) : null,
            ),
            const SizedBox(height: 6),
            Center(child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver'))),
          ],
        ),
      ),
    );
  }
}

class _DisputeReplySheet extends StatefulWidget {
  const _DisputeReplySheet();

  @override
  State<_DisputeReplySheet> createState() => _DisputeReplySheetState();
}

class _DisputeReplySheetState extends State<_DisputeReplySheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tu versión', style: AppText.h2),
              const SizedBox(height: 6),
              Text('Moderación leerá las dos versiones y el chat. Solo puedes responder una vez.', style: AppText.muted),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                maxLength: 1500,
                minLines: 3,
                maxLines: 6,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Qué pasó desde tu lado…'),
              ),
              const SizedBox(height: 8),
              AgroButton(
                label: 'Enviar mi versión',
                onTap: _text.text.trim().length >= 10 ? () => Navigator.pop(context, _text.text.trim()) : null,
              ),
            ],
          ),
        ),
      );
}

/// Símbolo de la marca para cada paso de la operación.
String _glyph(OperationStatus s) => switch (s) {
      OperationStatus.offerAccepted => 'deal',
      OperationStatus.pendingPayment || OperationStatus.paid => 'payment',
      OperationStatus.preparingDelivery => 'package',
      OperationStatus.inTransit => 'truck',
      OperationStatus.delivered || OperationStatus.completed || OperationStatus.confirmed => 'delivered',
      OperationStatus.cancelled => 'cancel',
      OperationStatus.dispute => 'flag',
    };

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.color});
  final OperationEvent event;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: CategoryGlyph(value: _glyph(event.status), size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.status.label, style: AppText.bodyStrong),
                  if (event.note != null && event.note!.isNotEmpty) Text(event.note!, style: AppText.muted.copyWith(fontSize: 12)),
                ],
              ),
            ),
            Text(timeAgo(event.at), style: AppText.muted.copyWith(fontSize: 11)),
          ],
        ),
      );
}

/// Calificación de la otra parte: el comprador evalúa al vendedor y el vendedor al comprador.
class _ReviewSheet extends ConsumerStatefulWidget {
  const _ReviewSheet({required this.operation});
  final Operation operation;

  @override
  ConsumerState<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends ConsumerState<_ReviewSheet> {
  final _comment = TextEditingController();
  final Map<String, int> _scores = {};
  bool _sending = false;
  String? _error;

  late final List<(String key, String label)> _axes = widget.operation.role == OperationRole.buyer
      ? const [('accuracy', 'Exactitud (lo que ofreció)'), ('fulfillment', 'Cumplimiento'), ('communication', 'Comunicación')]
      : const [('payment', 'Pago'), ('reception', 'Recepción'), ('communication', 'Comunicación')];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(operationsRepositoryProvider).review(widget.operation.id, _scores, _comment.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final complete = _axes.every((a) => _scores.containsKey(a.$1));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Califica a ${widget.operation.counterpart}', style: AppText.h2),
            const SizedBox(height: 12),
            for (final a in _axes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(a.$2, style: AppText.bodyText)),
                    for (var i = 1; i <= 5; i++)
                      GestureDetector(
                        onTap: () => setState(() => _scores[a.$1] = i),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            (_scores[a.$1] ?? 0) >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                            size: 30,
                            color: AppColors.clay,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Comentario (opcional)'),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: AppText.muted.copyWith(color: AppColors.danger))),
            AgroButton(label: 'Enviar calificación', loading: _sending, onTap: complete && !_sending ? _send : null),
          ],
        ),
      ),
    );
  }
}

/// Desglose de lo que se va a pagar, con la comisión de AgroLink.
class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.quote});
  final PaymentQuote quote;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line, width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('PAGO EN LA APP', style: AppText.overline),
            const SizedBox(height: 10),
            _MoneyRow(label: 'Producto', value: quote.productAmount),
            if (quote.deliveryAmount > 0) ...[
              const SizedBox(height: 6),
              _MoneyRow(label: 'Entrega del vendedor', value: quote.deliveryAmount),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: AppColors.line),
            ),
            _MoneyRow(label: 'Pagas', value: quote.total, strong: true),
            const SizedBox(height: 6),
            _MoneyRow(label: 'Comisión AgroLink (${quote.commissionLabel})', value: quote.commission, muted: true),
            const SizedBox(height: 2),
            _MoneyRow(label: 'Recibe el vendedor', value: quote.sellerAmount, muted: true),
            const SizedBox(height: 10),
            Text(
              'AgroLink retiene tu pago. Se le entrega al vendedor cuando los dos confirmen la '
              'entrega con su código. Si se cancela, se te devuelve.',
              style: AppText.muted.copyWith(fontSize: 12),
            ),
          ],
        ),
      );
}

/// Pago ya hecho: en qué va el dinero y el desglose que se acordó.
class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.operation, required this.payment});
  final Operation operation;
  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final color = payment.released
        ? AppColors.success
        : payment.refunded
            ? AppColors.danger
            : AppColors.forest;
    final buyer = operation.role == OperationRole.buyer;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                payment.released
                    ? Icons.check_circle_rounded
                    : payment.refunded
                        ? Icons.undo_rounded
                        : Icons.lock_rounded,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(payment.statusLabel, style: AppText.bodyStrong)),
            ],
          ),
          const SizedBox(height: 12),
          _MoneyRow(label: 'Producto', value: payment.productAmount),
          if (payment.deliveryAmount > 0) ...[
            const SizedBox(height: 6),
            _MoneyRow(label: 'Entrega del vendedor', value: payment.deliveryAmount),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.line),
          ),
          _MoneyRow(label: buyer ? 'Pagaste' : 'Pagó el comprador', value: payment.total, strong: true),
          const SizedBox(height: 6),
          _MoneyRow(
            label: 'Comisión AgroLink (${payment.commissionLabel})',
            value: payment.commission,
            muted: true,
          ),
          const SizedBox(height: 2),
          _MoneyRow(
            label: buyer ? 'Recibe el vendedor' : 'Recibes',
            value: payment.sellerAmount,
            muted: true,
          ),
          const SizedBox(height: 10),
          Text('Forma de pago: ${payment.method.label}', style: AppText.muted.copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}

/// Los dos códigos: qué falta para que el pago se libere.
class _EscrowSteps extends StatelessWidget {
  const _EscrowSteps({required this.operation});
  final Operation operation;

  @override
  Widget build(BuildContext context) {
    final seller = operation.role == OperationRole.seller;
    final sellerDone = seller ? operation.iConfirmed : operation.otherConfirmed;
    final buyerDone = seller ? operation.otherConfirmed : operation.iConfirmed;

    Widget step(bool done, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(
                done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: done ? AppColors.success : AppColors.line,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: done
                      ? AppText.bodyText
                      : AppText.muted.copyWith(fontSize: 13),
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('PARA LIBERAR EL PAGO', style: AppText.overline),
          const SizedBox(height: 10),
          step(sellerDone, 'El vendedor escribió el código del comprador'),
          step(buyerDone, 'El comprador escribió el código del vendedor'),
          const SizedBox(height: 4),
          Text(
            sellerDone && buyerDone
                ? 'Los dos confirmaron: el pago ya se le entregó al vendedor.'
                : 'Falta un código. Mientras tanto el dinero sigue retenido por AgroLink.',
            style: AppText.muted.copyWith(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Renglón de dinero del desglose.
class _MoneyRow extends StatelessWidget {
  const _MoneyRow({required this.label, required this.value, this.strong = false, this.muted = false});
  final String label;
  final double value;
  final bool strong;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? AppText.bodyStrong
        : muted
            ? AppText.muted.copyWith(fontSize: 12)
            : AppText.bodyText.copyWith(fontSize: 13);
    return Row(
      children: [
        Expanded(child: Text(label, style: style, maxLines: 2, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 10),
        Text(formatMoney(value), style: strong ? AppText.title : style),
      ],
    );
  }
}

/// Elegir cómo pagar.
class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.operation});
  final Operation operation;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  PaymentMethod _method = PaymentMethod.spei;

  @override
  Widget build(BuildContext context) {
    final q = widget.operation.paymentQuote;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Cómo quieres pagar?', style: AppText.h2),
          if (q != null) ...[
            const SizedBox(height: 4),
            Text('Total: ${formatMoney(q.total)}', style: AppText.muted),
          ],
          const SizedBox(height: 16),
          for (final m in PaymentMethod.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Pressable(
                scale: 0.98,
                onTap: () => setState(() => _method = m),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _method == m ? AppColors.forest.withValues(alpha: 0.10) : AppColors.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _method == m ? AppColors.forest : AppColors.line,
                      width: _method == m ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _method == m ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                        color: _method == m ? AppColors.forest : AppColors.line,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.label, style: AppText.bodyStrong),
                            Text(m.hint, style: AppText.muted.copyWith(fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          AgroButton(
            label: 'Continuar',
            icon: Icons.lock_outline_rounded,
            tone: ButtonTone.lime,
            onTap: () => Navigator.pop(context, _method),
          ),
        ],
      ),
    );
  }
}
