import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/product_art.dart';
import '../../moderation/data/moderation_repository.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../application/chat_controller.dart';
import '../domain/chat.dart';
import 'inbox_screen.dart';
import 'location_sheet.dart';
import 'offer_sheet.dart';
import '../../../core/utils/poller.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  /// Reportar a la otra persona de la conversación: motivo + descripción obligatoria.
  Future<void> _reportUser(Conversation c) async {
    final id = c.counterpartId;
    if (id == null) {
      showAgroSnack(context, 'No pudimos identificar al usuario.', emoji: '⚠️');
      return;
    }
    final result = await showReportSheet(context, title: 'Reportar a ${c.counterpart}');
    if (result == null || !mounted) return;
    final (reason, description) = result;
    try {
      await ref.read(moderationRepositoryProvider).reportUser(id, reason, description: description);
      if (mounted) showAgroSnack(context, 'Reporte enviado', emoji: '🚩');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  static const _pollEvery = Duration(seconds: 4);

  final _input = TextEditingController();
  late final ChatController _chat = ref.read(chatProvider.notifier);
  Poller? _poll;
  bool _firstLoadFailed = false;

  @override
  void initState() {
    super.initState();
    _chat.setOpen(widget.conversationId);
    Future.microtask(_firstLoad);
    // Polling: pide solo los mensajes nuevos (after_id) y, de paso, el servidor
    // marca como leídos los de la otra persona.
    _poll = Poller(_pollEvery, () => _chat.loadMessages(widget.conversationId));
  }

  Future<void> _firstLoad() async {
    final ok = await _chat.loadMessages(widget.conversationId);
    if (mounted) setState(() => _firstLoadFailed = !ok);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _chat.setOpen(null);
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    _chat.sendText(widget.conversationId, text);
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(conversationProvider(widget.conversationId));
    if (c == null) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Conversación no encontrada',
          message: 'Puede que haya sido archivada.',
        ),
      );
    }
    final messages = c.messages.reversed.toList();

    // Una oferta por turno: si hay una abierta, nadie hace otra hasta que se responda.
    final now = DateTime.now();
    final openOffer = messages.where((m) =>
        m.offer != null &&
        m.offer!.status.isOpen &&
        (m.offer!.expiresAt == null || m.offer!.expiresAt!.isAfter(now))).firstOrNull;
    final offerBlock = openOffer == null
        ? null
        : openOffer.mine
            ? 'Ya hiciste una oferta. Espera a que la acepten o la rechacen (o cancélala) para hacer otra.'
            : 'Tienes una oferta por responder. Acéptala o recházala antes de hacer otra.';
    // La operación más reciente que salió de una oferta aceptada en este chat.
    final operationId = messages.map((m) => m.offer?.operationId).whereType<String>().firstOrNull;

    return Scaffold(
      body: Column(
        children: [
          _ChatHeader(
            conversation: c,
            onReport: () => _reportUser(c),
            onDelete: () async {
              if (await confirmDeleteChat(context, ref, c) && context.mounted) context.pop();
            },
          ),
          if (operationId != null) _OperationBanner(operationId: operationId),
          Expanded(
            child: !c.messagesLoaded
                ? (_firstLoadFailed
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('No pudimos cargar los mensajes.', style: AppText.muted),
                              const SizedBox(height: 12),
                              AgroButton(label: 'Reintentar', tone: ButtonTone.light, height: 44, onTap: _firstLoad),
                            ],
                          ),
                        ),
                      )
                    : const Center(child: CircularProgressIndicator()))
                : messages.isEmpty
                    ? const Center(child: Text('Escribe el primer mensaje', style: AppText.muted))
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                          final m = messages[i];
                          return FadeSlideIn(
                            key: ValueKey(m.id),
                            offset: 12,
                            child: _MessageItem(
                              conversation: c,
                              message: m,
                              onRetry: () => _chat.retry(widget.conversationId, m.id),
                            ),
                          );
                        },
                      ),
          ),
          _Composer(
            controller: _input,
            onSend: _send,
            offerBlocked: offerBlock != null,
            onOffer: () => offerBlock != null
                ? showAgroSnack(context, offerBlock, emoji: '⏳')
                : showOfferSheet(context, c),
            onLocation: () => showLocationSheet(context, c),
          ),
        ],
      ),
    );
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({required this.conversation, required this.onReport, required this.onDelete});
  final Conversation conversation;
  final VoidCallback onReport;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 14),
          child: Column(
            children: [
              Row(
                children: [
                  CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                  const SizedBox(width: 10),
                  // Tocar el nombre abre el perfil de la otra persona con sus publicaciones.
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: c.counterpartId == null ? null : () => context.push('/users/${c.counterpartId}'),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: AppColors.forest,
                            child: Text(
                              c.counterpart.isEmpty ? '?' : c.counterpart.substring(0, 1),
                              style: AppText.title.copyWith(color: AppColors.lime),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.counterpart, style: AppText.title, overflow: TextOverflow.ellipsis),
                                Text(
                                  c.counterpartId == null ? 'Sobre una publicación' : 'Ver perfil',
                                  style: AppText.muted.copyWith(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CircleIconButton(
                    icon: Icons.delete_outline_rounded,
                    background: AppColors.cream,
                    size: 42,
                    onTap: onDelete,
                  ),
                  const SizedBox(width: 6),
                  CircleIconButton(
                    icon: Icons.flag_outlined,
                    background: AppColors.cream,
                    size: 42,
                    onTap: onReport,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Pressable(
                scale: 0.98,
                onTap: () => context.push('/listing/${c.listingId}'),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: ProductArt(emoji: c.listingEmoji, colorKey: c.listingColorKey, imageUrl: c.listingCoverUrl, radius: 12, emojiSize: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.listingTitle, style: AppText.bodyStrong.copyWith(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('${formatMoney(c.listingPrice)} ${c.priceSuffix}', style: AppText.muted.copyWith(fontSize: 12)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageItem extends StatelessWidget {
  const _MessageItem({required this.conversation, required this.message, required this.onRetry});

  final Conversation conversation;
  final ChatMessage message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final m = message;

    final bubble = m.offer != null
        ? _OfferBubble(conversation: conversation, message: m)
        : m.location != null
            ? LocationBubble(message: m)
            : Opacity(
      opacity: m.pending ? 0.6 : 1,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: m.mine ? AppColors.forest : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(m.mine ? 22 : 6),
            bottomRight: Radius.circular(m.mine ? 6 : 22),
          ),
        ),
        child: Text(
          m.text,
          style: AppText.bodyText.copyWith(color: m.mine ? Colors.white : AppColors.text),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          bubble,
          Padding(
            padding: const EdgeInsets.only(top: 3, left: 6, right: 6),
            child: m.failed
                ? GestureDetector(
                    onTap: onRetry,
                    child: Text(
                      'No se envió · toca para reintentar',
                      style: AppText.muted.copyWith(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w700),
                    ),
                  )
                : Text(m.pending ? 'Enviando…' : formatTime(m.at), style: AppText.muted.copyWith(fontSize: 10.5)),
          ),
        ],
      ),
    );
  }
}

class _OfferBubble extends ConsumerStatefulWidget {
  const _OfferBubble({required this.conversation, required this.message});

  final Conversation conversation;
  final ChatMessage message;

  @override
  ConsumerState<_OfferBubble> createState() => _OfferBubbleState();
}

class _OfferBubbleState extends ConsumerState<_OfferBubble> {
  bool _busy = false;

  Color _statusColor(OfferStatus s) => switch (s) {
        OfferStatus.accepted => AppColors.success,
        OfferStatus.rejected || OfferStatus.cancelled || OfferStatus.expired => AppColors.danger,
        OfferStatus.countered => AppColors.honey,
        OfferStatus.sent => AppColors.sky,
      };

  Future<void> _respond(String action) async {
    setState(() => _busy = true);
    final error = await ref
        .read(chatProvider.notifier)
        .respondOffer(widget.conversation.id, widget.message.offer!.id, action);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) showAgroSnack(context, error, emoji: '⚠️');
  }

  /// Aceptar crea la operación y no tiene vuelta atrás: primero se confirma en una pantalla aparte.
  Future<void> _confirmAccept() async {
    final offer = widget.message.offer!;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => _AcceptOfferSheet(conversation: widget.conversation, offer: offer),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    final chat = ref.read(chatProvider.notifier);
    final error = await chat.respondOffer(widget.conversation.id, offer.id, 'accept');
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      showAgroSnack(context, error, emoji: '⚠️');
      return;
    }
    final operationId = chat
        .byId(widget.conversation.id)
        ?.messages
        .map((m) => m.offer)
        .whereType<Offer>()
        .where((o) => o.id == offer.id)
        .firstOrNull
        ?.operationId;
    await _showAccepted(operationId);
  }

  Future<void> _showAccepted(String? operationId) {
    return showDialog<void>(
      context: context,
      builder: (dialog) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                child: const Icon(Icons.handshake_rounded, size: 40, color: AppColors.ink),
              ),
              const SizedBox(height: 16),
              const Text('¡Trato hecho!', style: AppText.h2, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              const Text(
                'Aceptaste la oferta y se creó la operación. Ahí acuerdan el pago y la entrega, '
                'y está el PIN para confirmar que la mercancía llegó.',
                style: AppText.muted,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              if (operationId != null)
                AgroButton(
                  label: 'Ver operación y PIN',
                  icon: Icons.arrow_forward_rounded,
                  tone: ButtonTone.lime,
                  onTap: () {
                    Navigator.of(dialog).pop();
                    context.push('/operations/$operationId');
                  },
                ),
              TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Seguir en el chat')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.message.offer!;
    final mine = widget.message.mine;
    final dark = mine;

    // Una oferta abierta cuyo plazo ya pasó se ve vencida sin esperar al servidor.
    final expired = offer.status.isOpen && offer.expiresAt != null && offer.expiresAt!.isBefore(DateTime.now());
    final status = expired ? OfferStatus.expired : offer.status;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? AppColors.ink : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.ink : AppColors.line, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_offer_rounded, size: 16, color: dark ? AppColors.lime : AppColors.forest),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  mine ? 'TU OFERTA' : 'OFERTA RECIBIDA',
                  style: AppText.overline.copyWith(color: dark ? Colors.white60 : AppColors.muted),
                ),
              ),
              StatusPill(label: status.label, color: _statusColor(status)),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              TextSpan(
                text: formatMoney(offer.amount),
                style: AppText.price.copyWith(color: dark ? AppColors.bone : AppColors.text, fontSize: 26),
              ),
              TextSpan(
                text: ' ${widget.conversation.priceSuffix}',
                style: AppText.muted.copyWith(color: dark ? Colors.white60 : AppColors.muted),
              ),
            ]),
          ),
          Text(
            '× ${offer.quantity.toStringAsFixed(0)}  ·  Total ${formatMoney(offer.total)}',
            style: AppText.muted.copyWith(fontSize: 12, color: dark ? Colors.white60 : AppColors.muted),
          ),
          if (status == OfferStatus.accepted && offer.operationId != null) ...[
            const SizedBox(height: 12),
            AgroButton(
              label: 'Ver operación y PIN',
              icon: Icons.handshake_outlined,
              tone: ButtonTone.lime,
              height: 42,
              onTap: () => context.push('/operations/${offer.operationId}'),
            ),
          ],
          if (status.isOpen) ...[
            const SizedBox(height: 14),
            if (_busy)
              const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)))
            else if (mine)
              AgroButton(
                label: 'Cancelar oferta',
                tone: ButtonTone.light,
                height: 44,
                onTap: () => _respond('cancel'),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: AgroButton(label: 'Rechazar', tone: ButtonTone.light, height: 44, onTap: () => _respond('reject')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AgroButton(label: 'Aceptar', tone: ButtonTone.lime, height: 44, onTap: _confirmAccept),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// Pantalla de confirmación antes de aceptar una oferta: resume lo que se acepta y qué pasa después.
class _AcceptOfferSheet extends StatelessWidget {
  const _AcceptOfferSheet({required this.conversation, required this.offer});
  final Conversation conversation;
  final Offer offer;

  Widget _row(String label, String value, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppText.muted)),
            Text(value, style: big ? AppText.price.copyWith(fontSize: 24) : AppText.bodyStrong),
          ],
        ),
      );

  Widget _point(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.forest),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppText.muted.copyWith(fontSize: 13))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 18),
            const Text('¿Aceptar esta oferta?', style: AppText.h2),
            const SizedBox(height: 4),
            Text(conversation.listingTitle, style: AppText.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line, width: 1.2),
              ),
              child: Column(
                children: [
                  _row('Precio', '${formatMoney(offer.amount)} ${conversation.priceSuffix}'),
                  _row('Cantidad', offer.quantity.toStringAsFixed(0)),
                  const Divider(color: AppColors.line, height: 14),
                  _row('Total', formatMoney(offer.total), big: true),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _point(Icons.handshake_outlined, 'Se crea una operación con ${conversation.counterpart} y ya no se puede cambiar el precio ni la cantidad.'),
            _point(Icons.pin_outlined, 'Se genera un PIN de entrega para confirmar que la mercancía llegó.'),
            _point(Icons.info_outline_rounded, 'Si después no se concreta, la operación se puede cancelar indicando el motivo.'),
            const SizedBox(height: 10),
            AgroButton(
              label: 'Sí, aceptar oferta',
              icon: Icons.check_rounded,
              tone: ButtonTone.lime,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            AgroButton(label: 'Volver', tone: ButtonTone.light, onTap: () => Navigator.of(context).pop(false)),
          ],
        ),
      ),
    );
  }
}

/// Acceso directo a la operación (estado, pago y PIN de entrega) desde el mismo chat.
class _OperationBanner extends StatelessWidget {
  const _OperationBanner({required this.operationId});
  final String operationId;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Pressable(
        scale: 0.98,
        onTap: () => context.push('/operations/$operationId'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.lime,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.handshake_outlined, color: AppColors.ink, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Operación #$operationId · ver estado y PIN de entrega',
                  style: const TextStyle(fontFamily: AppText.body, fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: AppColors.ink, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.onSend,
    required this.onOffer,
    required this.onLocation,
    this.offerBlocked = false,
  });

  /// Hay una oferta abierta: el botón se ve apagado y al tocarlo explica por qué.
  final bool offerBlocked;

  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onOffer;
  final VoidCallback onLocation;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Pressable(
                scale: 0.88,
                onTap: onOffer,
                child: Opacity(
                  opacity: offerBlocked ? 0.45 : 1,
                  child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(18)),
                  child: const Row(
                    children: [
                      Icon(Icons.local_offer_rounded, color: AppColors.ink, size: 18),
                      SizedBox(width: 6),
                      Text('Oferta', style: TextStyle(fontFamily: AppText.body, fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                    ],
                  ),
                ),
                ),
              ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: Icons.place_outlined,
                background: AppColors.cream,
                color: AppColors.lime,
                size: 50,
                onTap: onLocation,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  onSubmitted: (_) => onSend(),
                  textInputAction: TextInputAction.send,
                  style: AppText.bodyStrong,
                  decoration: InputDecoration(
                    hintText: 'Escribe un mensaje…',
                    hintStyle: AppText.muted,
                    filled: true,
                    fillColor: AppColors.cream,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: Icons.arrow_upward_rounded,
                background: AppColors.ink,
                color: AppColors.lime,
                size: 50,
                onTap: onSend,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
