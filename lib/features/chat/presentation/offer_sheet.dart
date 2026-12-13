import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/product_art.dart';
import '../application/chat_controller.dart';
import '../domain/chat.dart';

/// Abre la hoja de oferta. Devuelve true si se envió.
Future<bool> showOfferSheet(BuildContext context, Conversation conversation) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(21))),
    builder: (_) => _OfferSheet(conversation: conversation),
  );
  return sent ?? false;
}

class _OfferSheet extends ConsumerStatefulWidget {
  const _OfferSheet({required this.conversation});
  final Conversation conversation;

  @override
  ConsumerState<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends ConsumerState<_OfferSheet> {
  // Precio y cantidad se pueden escribir a mano o ajustar con los botones.
  late final _amountCtrl = TextEditingController(text: _fmt((widget.conversation.listingPrice * 0.92 / 10).round() * 10.0));
  late final _qtyCtrl = TextEditingController(text: _fmt(_initialQty));
  late bool _delivery = false;
  bool _sending = false;

  static String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double get _amount => double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
  double get _qty => double.tryParse(_qtyCtrl.text.replaceAll(',', '')) ?? 0;

  void _setAmount(double v) => setState(() => _amountCtrl.text = _fmt(v));
  void _setQty(double v) => setState(() => _qtyCtrl.text = _fmt(v));

  @override
  void dispose() {
    _amountCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  double get _list => widget.conversation.listingPrice;

  /// Cuánto hay disponible (0 = el vendedor no lo dijo: no se limita).
  double get _available => widget.conversation.listingAvailable;

  /// Se vende por peso: la oferta pregunta cuántos kilos quiere el comprador.
  bool get _byWeight => widget.conversation.pricePerWeight;

  /// Nombre de lo que se pide, para que la pregunta no sea un «Cantidad» a secas.
  String get _unitName {
    final unit = widget.conversation.listingUnit.trim().toLowerCase();
    if (_byWeight || unit == 'kg' || unit == 'kilogramo' || unit == 'kilogramos') return 'kilos';
    if (unit.isEmpty) return 'unidades';
    return unit.endsWith('s') ? unit : '${unit}s';
  }

  /// Arranca en 1, salvo por peso: ahí se empieza en algo realista (10 kg o lo que haya).
  double get _initialQty {
    if (!_byWeight) return 1;
    final start = _available > 0 ? math.min(10.0, _available) : 10.0;
    return start <= 0 ? 1 : start;
  }

  /// Cuánto sube o baja cada toque de + y −, según el tamaño de lo que se vende.
  double get _qtyStep {
    if (!_byWeight) return 1;
    if (_available >= 1000) return 50;
    if (_available >= 200) return 10;
    return 5;
  }

  double _bound(double v, double step) => math.max(step, math.min(_list * 2, v));

  /// La cantidad nunca baja de un paso ni pasa de lo disponible.
  double _boundQty(double v) {
    final min = _byWeight ? _qtyStep : 1.0;
    final capped = _available > 0 ? math.min(v, _available) : v;
    return math.max(min, capped);
  }

  double get _deliveryCost =>
      _delivery ? (widget.conversation.deliveryCost ?? 0) : 0;

  double get _total => _amount * _qty + _deliveryCost;

  Future<void> _send(String conversationId) async {
    setState(() => _sending = true);
    final error = await ref
        .read(chatProvider.notifier)
        .sendOffer(conversationId, _amount, _qty, delivery: _delivery);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _sending = false);
      showAgroSnack(context, error, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.conversation;
    final discount = _list == 0 ? 0 : ((1 - _amount / _list) * 100).round();
    final step = _list >= 1000 ? 100.0 : (_list >= 100 ? 10.0 : 1.0);

    // Con los kilos, la entrega y el desglose la hoja ya no cabe en pantallas chicas: se desplaza.
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 14, 24, MediaQuery.of(context).viewInsets.bottom + 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(9)),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: ProductArt(emoji: c.listingEmoji, colorKey: c.listingColorKey, imageUrl: c.listingCoverUrl, radius: 16, emojiSize: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.listingTitle, style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('Precio publicado: ${formatMoney(_list)} ${c.priceSuffix}', style: AppText.muted),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(_byWeight ? 'TU OFERTA POR KILO' : 'TU OFERTA', style: AppText.overline),
          const SizedBox(height: 8),
          Row(
            children: [
              _StepButton(icon: Icons.remove_rounded, onTap: () => _setAmount(_bound(_amount - step, step))),
              Expanded(
                child: Column(
                  children: [
                    TextField(
                      controller: _amountCtrl,
                      onChanged: (_) => setState(() {}),
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      style: AppText.price.copyWith(fontSize: 38),
                      decoration: const InputDecoration(
                        prefixText: '\$ ',
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '0',
                      ),
                    ),
                    Text(
                      discount > 0 ? '$discount% debajo del precio' : 'Igual o arriba del precio',
                      style: AppText.label.copyWith(color: discount > 0 ? AppColors.clay : AppColors.forest),
                    ),
                  ],
                ),
              ),
              _StepButton(icon: Icons.add_rounded, onTap: () => _setAmount(_bound(_amount + step, step))),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              for (final pct in const [5, 10, 15])
                AgroChip(
                  dense: true,
                  label: '-$pct%',
                  selected: discount == pct,
                  onTap: () => _setAmount((_list * (100 - pct) / 100 / step).round() * step),
                ),
            ],
          ),
          const SizedBox(height: 22),
          // Cantidad. Cuando el precio es por kilo se pregunta directo cuántos kilos quiere,
          // con pasos acordes a lo que hay y sin dejar pedir más de lo disponible.
          Text(
            _byWeight ? '¿Cuántos kilos quieres?' : 'Cantidad que quieres',
            style: AppText.title,
          ),
          if (_available > 0) ...[
            const SizedBox(height: 2),
            Text('Disponible: ${_fmt(_available)} ${_unitName}', style: AppText.muted.copyWith(fontSize: 12)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _StepButton(icon: Icons.remove_rounded, small: true, onTap: () => _setQty(_boundQty(_qty - _qtyStep))),
              Expanded(
                child: TextField(
                  controller: _qtyCtrl,
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: AppText.h3,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: _fmt(_initialQty),
                    suffixText: _byWeight ? 'kg' : widget.conversation.listingUnit,
                  ),
                ),
              ),
              _StepButton(icon: Icons.add_rounded, small: true, onTap: () => _setQty(_boundQty(_qty + _qtyStep))),
            ],
          ),
          if (_byWeight) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kg in _quickKilos)
                  AgroChip(
                    dense: true,
                    label: '${_fmt(kg)} kg',
                    selected: _qty == kg,
                    onTap: () => _setQty(kg),
                  ),
                if (_available > 0)
                  AgroChip(
                    dense: true,
                    label: 'Todo (${_fmt(_available)} kg)',
                    selected: _qty == _available,
                    onTap: () => _setQty(_available),
                  ),
              ],
            ),
          ],
          // El vendedor ofreció llevarlo: el viaje se cobra aparte del producto.
          if (c.sellerDelivery) ...[
            const SizedBox(height: 18),
            _DeliveryOption(
              cost: c.deliveryCost ?? 0,
              radiusKm: c.deliveryRadiusKm,
              selected: _delivery,
              onChanged: (v) => setState(() => _delivery = v),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                _TotalRow(
                  label: _byWeight
                      ? '${_fmt(_qty)} kg × ${formatMoney(_amount)}'
                      : '${_fmt(_qty)} ${_unitName} × ${formatMoney(_amount)}',
                  value: formatMoney(_amount * _qty),
                ),
                if (_delivery) ...[
                  const SizedBox(height: 6),
                  _TotalRow(label: 'Entrega del vendedor', value: formatMoney(_deliveryCost)),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AppColors.line),
                ),
                _TotalRow(label: 'Total', value: formatMoney(_total), strong: true),
              ],
            ),
          ),
          const SizedBox(height: 22),
          AgroButton(
            label: _sending ? 'Enviando…' : 'Enviar oferta',
            icon: Icons.local_offer_rounded,
            tone: ButtonTone.lime,
            onTap: (_sending || _amount <= 0 || _qty <= 0) ? null : () => _send(c.id),
          ),
        ],
      ),
    );
  }

  /// Atajos de kilos: los típicos que quepan en lo disponible.
  List<double> get _quickKilos {
    const options = [10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0];
    final fit = options.where((k) => _available <= 0 || k < _available).toList();
    return fit.length <= 4 ? fit : fit.sublist(0, 4);
  }
}

/// Renglón del desglose del total.
class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: strong ? AppText.bodyStrong : AppText.muted.copyWith(fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        Text(value, style: strong ? AppText.title : AppText.bodyStrong.copyWith(fontSize: 13)),
      ],
    );
  }
}

/// «¿Quieres que el vendedor te lo lleve?» con el monto de su viaje.
class _DeliveryOption extends StatelessWidget {
  const _DeliveryOption({
    required this.cost,
    required this.radiusKm,
    required this.selected,
    required this.onChanged,
  });

  final double cost;
  final int? radiusKm;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      onTap: () => onChanged(!selected),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.forest.withValues(alpha: 0.10) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.forest : AppColors.line, width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              color: selected ? AppColors.forest : AppColors.line,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Que el vendedor me lo lleve', style: AppText.bodyStrong),
                  Text(
                    radiusKm == null
                        ? 'Viaje: ${formatMoney(cost)}'
                        : 'Viaje: ${formatMoney(cost)} · hasta $radiusKm km',
                    style: AppText.muted.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap, this.small = false});

  final IconData icon;
  final VoidCallback onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final s = small ? 38.0 : 52.0;
    return Pressable(
      scale: 0.88,
      onTap: onTap,
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(s * 0.26),
          border: Border.all(color: AppColors.line, width: 1.2),
        ),
        child: Icon(icon, color: AppColors.ink, size: small ? 18 : 24),
      ),
    );
  }
}
