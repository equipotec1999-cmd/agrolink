import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/layout/responsive.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/utils/document_picker.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/product_art.dart';
import '../../auth/application/auth_controller.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/catalog.dart';
import '../../chat/application/chat_controller.dart';
import '../../../shared/widgets/ask_text_dialog.dart';
import '../../moderation/data/moderation_repository.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../../my_listings/data/my_listings_repository.dart';
import '../../chat/presentation/offer_sheet.dart';
import '../application/listing_providers.dart';
import '../domain/listing.dart';
import 'widgets/listing_widgets.dart';
import '../../featured/data/featured_repository.dart';
import '../../featured/presentation/featured_sheets.dart';

class ListingDetailScreen extends ConsumerWidget {
  const ListingDetailScreen({super.key, required this.id, this.heroTag});

  final String id;
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(listingByIdProvider(id));
    return async.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.forest))),
      error: (e, _) => const Scaffold(
        body: EmptyState(icon: Icons.wifi_off_rounded, title: 'Error', message: 'No pudimos cargar la publicación.'),
      ),
      data: (listing) => listing == null
          ? const Scaffold(
              body: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No encontrada',
                message: 'La publicación ya no está disponible.',
              ),
            )
          : _DetailView(listing: listing, heroTag: heroTag),
    );
  }
}

class _DetailView extends ConsumerStatefulWidget {
  const _DetailView({required this.listing, this.heroTag});
  final Listing listing;
  final String? heroTag;

  @override
  ConsumerState<_DetailView> createState() => _DetailViewState();
}

class _DetailViewState extends ConsumerState<_DetailView> {
  int _photo = 0;
  final _galleryCtrl = PageController();

  @override
  void dispose() {
    _galleryCtrl.dispose();
    super.dispose();
  }
  bool _fullSpecs = false;

  Listing get l => widget.listing;

  Future<void> _contact() async {
    if (ref.read(authProvider) == null) {
      context.push('/login');
      return;
    }
    try {
      final convId = await ref.read(chatProvider.notifier).openFor(l);
      if (mounted) context.push('/chat/$convId');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '💬');
    }
  }

  Future<void> _offer() async {
    if (ref.read(authProvider) == null) {
      context.push('/login');
      return;
    }
    final ctrl = ref.read(chatProvider.notifier);
    try {
      final convId = await ctrl.openFor(l);
      final conv = ctrl.byId(convId);
      if (conv == null || !mounted) return;
      final sent = await showOfferSheet(context, conv);
      if (sent && mounted) context.push('/chat/$convId');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '🏷️');
    }
  }

  Future<void> _openReportSheet({bool user = false}) async {
    if (ref.read(authProvider) == null) {
      context.push('/login');
      return;
    }
    final result = await showReportSheet(context, title: user ? 'Reportar vendedor' : 'Reportar publicación');
    if (result == null || !mounted) return;
    final (reason, description) = result;
    try {
      final repo = ref.read(moderationRepositoryProvider);
      if (user) {
        await repo.reportUser(l.seller.id, reason, description: description);
      } else {
        await repo.reportListing(l.id, reason, description: description);
      }
      if (mounted) showAgroSnack(context, 'Reporte enviado', emoji: '🚩');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  /// Moderación: destacar por N días (o quitar el destacado).
  Future<void> _featureAction() async {
    final days = await askFeatureDays(
      context,
      title: l.featured ? 'Publicación destacada' : 'Destacar publicación',
      canRemove: l.featured,
    );
    if (days == null || !mounted) return;
    final repo = ref.read(featuredRepositoryProvider);
    try {
      if (days == 0) {
        await repo.unfeatureListing(l.id);
      } else {
        await repo.featureListing(l.id, days);
      }
      ref.invalidate(listingByIdProvider(l.id));
      ref.invalidate(feedProvider);
      ref.invalidate(weeklyProvider);
      if (mounted) {
        showAgroSnack(context, days == 0 ? 'Ya no está destacada' : 'Destacada por $days día${days == 1 ? '' : 's'}', emoji: '⭐');
      }
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  Future<void> _modAction({required bool suspend}) async {
    final reason = await askText(context, title: suspend ? 'Motivo para suspender' : 'Motivo para eliminar', hint: 'Explica brevemente (mínimo 5)', minLength: 5);
    if (reason == null || !mounted) return;
    try {
      final repo = ref.read(moderationRepositoryProvider);
      suspend ? await repo.suspendListing(l.id, reason) : await repo.deleteListing(l.id, reason);
      ref.invalidate(moderationQueueProvider);
      ref.invalidate(listingByIdProvider(l.id));
      if (!mounted) return;
      showAgroSnack(context, suspend ? 'Publicación suspendida' : 'Publicación eliminada', emoji: '🛡️');
      context.pop();
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  bool _busy = false;

  /// Dueño: enviar a revisión un borrador, o reenviar una rechazada/suspendida ya corregida.
  Future<void> _ownerAction({required bool resubmit}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(myListingsRepositoryProvider);
      resubmit ? await repo.resubmit(l.id) : await repo.publish(l.id);
      ref.invalidate(myListingsProvider);
      ref.invalidate(listingByIdProvider(l.id));
      if (mounted) showAgroSnack(context, 'Enviada a revisión', emoji: '✅');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Moderador: aprobar o rechazar desde la propia vista previa, sin volver a la cola.
  Future<void> _review({required bool approve}) async {
    if (_busy) return;
    String? reason;
    if (!approve) {
      reason = await askText(context, title: 'Motivo del rechazo', hint: 'Se le muestra al vendedor');
      if (reason == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(moderationRepositoryProvider);
      approve ? await repo.approve(l.id) : await repo.reject(l.id, reason!);
      ref.invalidate(moderationQueueProvider);
      ref.invalidate(listingByIdProvider(l.id));
      if (!mounted) return;
      showAgroSnack(context, approve ? 'Publicación aprobada' : 'Publicación rechazada', emoji: '🛡️');
      context.pop();
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Contenido de la barra inferior según quién mira y en qué estado está la publicación.
  /// null = sin barra: el dueño no se contacta a sí mismo y una vista previa no recibe ofertas.
  Widget? _bottomBar({required bool isMe, required bool canModerate}) {
    if (isMe) {
      switch (l.status) {
        case ListingStatus.rejected:
        case ListingStatus.suspended:
          return AgroButton(
            label: 'Corregir y reenviar a revisión',
            icon: Icons.send_rounded,
            tone: ButtonTone.lime,
            loading: _busy,
            onTap: () => _ownerAction(resubmit: true),
          );
        case ListingStatus.archived:
        case ListingStatus.expired:
          return AgroButton(
            label: 'Reactivar (pasa a revisión)',
            icon: Icons.restart_alt_rounded,
            tone: ButtonTone.lime,
            loading: _busy,
            onTap: () => _ownerAction(resubmit: true),
          );
        case ListingStatus.draft:
          return AgroButton(
            label: 'Enviar a revisión',
            icon: Icons.rocket_launch_outlined,
            tone: ButtonTone.lime,
            loading: _busy,
            onTap: () => _ownerAction(resubmit: false),
          );
        default:
          return null;
      }
    }
    if (l.isPreview) {
      if (canModerate && l.status == ListingStatus.pendingReview) {
        return Row(
          children: [
            Expanded(
              child: AgroButton(
                label: 'Rechazar',
                tone: ButtonTone.light,
                loading: _busy,
                onTap: () => _review(approve: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AgroButton(
                label: 'Aprobar',
                icon: Icons.check_rounded,
                tone: ButtonTone.lime,
                loading: _busy,
                onTap: () => _review(approve: true),
              ),
            ),
          ],
        );
      }
      return null;
    }
    return Row(
      children: [
        Expanded(
          child: AgroButton(
            label: 'Contactar',
            icon: Icons.chat_bubble_outline_rounded,
            tone: ButtonTone.light,
            onTap: _contact,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AgroButton(
            label: 'Hacer oferta',
            icon: Icons.local_offer_rounded,
            onTap: _offer,
          ),
        ),
      ],
    );
  }

  /// Copia al portapapeles un resumen de la publicación (no hay enlaces públicos todavía).
  Future<void> _copySummary() async {
    final where = l.location.short.trim() == ',' ? '' : ' · ${l.location.short}';
    await Clipboard.setData(ClipboardData(text: '${l.title}$where — AgroLink'));
    if (mounted) showAgroSnack(context, 'Datos copiados', emoji: '📋');
  }

  /// Fotos de la publicación (se deslizan; en computadora también con flechas).
  Widget _galleryView({required double counterBottom}) {
    final count = l.gallery.isEmpty ? 1 : l.gallery.length;
    return Stack(
      fit: StackFit.expand,
      children: [
                      PageView.builder(
                        controller: _galleryCtrl,
                        // Sin fotos reales todavía (listing publicado sin media): un solo
                        // "slide" con el arte de respaldo, en vez de dejar la pantalla en blanco.
                        itemCount: l.gallery.isEmpty ? 1 : l.gallery.length,
                        onPageChanged: (i) => setState(() => _photo = i),
                        itemBuilder: (context, i) => ProductArt(
                          emoji: l.placeholderEmoji,
                          imageUrl: l.hasRealPhotos ? l.gallery[i] : null,
                          colorKey: l.categoryId,
                          radius: 0,
                          emojiSize: 150,
                          variant: i,
                          heroTag: i == 0 ? widget.heroTag : null,
                        ),
                      ),
                      Positioned(
                        bottom: counterBottom,
                        right: 20,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.ink.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            '${_photo + 1}/${l.gallery.isEmpty ? 1 : l.gallery.length}',
                            style: AppText.label.copyWith(color: Colors.white),
                          ),
                        ),
                      ),
        if (count > 1 && isWide(context)) ...[
          Positioned(
            left: 12,
            top: 0,
            bottom: 0,
            child: Center(
              child: CircleIconButton(
                icon: Icons.chevron_left_rounded,
                onTap: () => _galleryCtrl.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 0,
            bottom: 0,
            child: Center(
              child: CircleIconButton(
                icon: Icons.chevron_right_rounded,
                onTap: () => _galleryCtrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Precio, datos, ficha, documentos, vendedor y acciones (igual en teléfono y computadora).
  List<Widget> _infoChildren({required ProductType type, required bool isMe, required bool canModerate, Widget? inlineBar}) {
    return [
                        if (l.isPreview) ...[
                          _PreviewBanner(listing: l, isOwner: isMe),
                          const SizedBox(height: 18),
                        ],
                        // 2. Precio
                        FadeSlideIn(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(child: PriceText(l, size: 32)),
                              if (l.negotiable)
                                const StatusPill(label: 'Negociable', color: AppColors.forest, icon: Icons.handshake_outlined),
                            ],
                          ),
                        ),
                        // El vendedor lo lleva: se avisa aquí porque cambia lo que va a pagar.
                        if (l.sellerDelivery) ...[
                          const SizedBox(height: 8),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 40),
                            child: Row(
                              children: [
                                const Icon(Icons.local_shipping_outlined, size: 16, color: AppColors.leaf),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    (l.deliveryCost ?? 0) == 0
                                        ? 'El vendedor puede llevarlo sin costo'
                                            '${l.deliveryRadiusKm != null ? ' (hasta ${l.deliveryRadiusKm} km)' : ''}'
                                        : 'El vendedor puede llevarlo por ${formatMoney(l.deliveryCost!)}'
                                            '${l.deliveryRadiusKm != null ? ' (hasta ${l.deliveryRadiusKm} km)' : ''}',
                                    style: AppText.muted.copyWith(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        // 3. Nombre
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 60),
                          child: Text(l.title, style: AppText.h2),
                        ),
                        const SizedBox(height: 10),
                        // 4. Ubicación aproximada
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 100),
                          child: Row(
                            children: [
                              const Icon(Icons.place_rounded, size: 16, color: AppColors.forest),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  // Sin permiso/posición del GPS la distancia es -1: no se imprime "a -1 km".
                                  l.location.hasKnownDistance
                                      ? '${l.location.short} · a ${l.location.distanceKm.toStringAsFixed(0)} km'
                                      : l.location.short,
                                  style: AppText.bodyStrong.copyWith(fontSize: 13),
                                ),
                              ),
                              const Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.muted),
                              const SizedBox(width: 3),
                              Text('Aprox.', style: AppText.muted.copyWith(fontSize: 11)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (inlineBar != null) ...[
                          inlineBar,
                          const SizedBox(height: 20),
                        ],
                        // 5. Información principal
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 140),
                          child: _KeyFacts(listing: l, type: type),
                        ),
                        const SizedBox(height: 24),
                        const Text('Descripción', style: AppText.h3),
                        const SizedBox(height: 8),
                        Text(l.description, style: AppText.bodyText),
                        const SizedBox(height: 28),
                        // 6. Ficha técnica
                        Row(
                          children: [
                            const Expanded(child: Text('Ficha técnica', style: AppText.h3)),
                            StatusPill(label: type.name, color: paletteFor(l.categoryId).deep),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (l.attributes.any((a) => a.verification != VerificationLevel.declared)) ...[
                          const _TrustLegend(),
                          const SizedBox(height: 12),
                        ],
                        AnimatedSize(
                          duration: const Duration(milliseconds: 380),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _SpecSheet(listing: l, type: type, expanded: _fullSpecs),
                        ),
                        if (l.attributes.length > 6)
                          Center(
                            child: TextButton.icon(
                              onPressed: () => setState(() => _fullSpecs = !_fullSpecs),
                              icon: AnimatedRotation(
                                turns: _fullSpecs ? 0.5 : 0,
                                duration: const Duration(milliseconds: 300),
                                child: const Icon(Icons.expand_more_rounded, color: AppColors.forest),
                              ),
                              label: Text(
                                _fullSpecs ? 'Ver menos' : 'Ver ficha completa (${l.attributes.length})',
                                style: AppText.label.copyWith(color: AppColors.forest),
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                        // 7. Documentación
                        _Documents(listing: l),
                        const SizedBox(height: 28),
                        // 8. Vendedor
                        _SellerCard(seller: l.seller),
                        const SizedBox(height: 18),
                        if (!isMe) ...[
                          Center(
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                TextButton.icon(
                                  onPressed: _openReportSheet,
                                  icon: const Icon(Icons.flag_outlined, size: 18, color: AppColors.muted),
                                  label: Text('Reportar publicación', style: AppText.label.copyWith(color: AppColors.muted)),
                                ),
                                TextButton.icon(
                                  onPressed: () => _openReportSheet(user: true),
                                  icon: const Icon(Icons.person_off_outlined, size: 18, color: AppColors.muted),
                                  label: Text('Reportar vendedor', style: AppText.label.copyWith(color: AppColors.muted)),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (canModerate) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.honey.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.honey, width: 1.2),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: const [
                                  Icon(Icons.shield_outlined, size: 18, color: AppColors.text),
                                  SizedBox(width: 6),
                                  Text('Acciones de moderación', style: AppText.title),
                                ]),
                                const SizedBox(height: 4),
                                const SizedBox(height: 10),
                                Row(children: [
                                  Expanded(
                                    child: AgroButton(
                                      label: 'Suspender',
                                      tone: ButtonTone.light,
                                      height: 44,
                                      onTap: () => _modAction(suspend: true),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AgroButton(
                                      label: 'Eliminar',
                                      tone: ButtonTone.lime,
                                      height: 44,
                                      onTap: () => _modAction(suspend: false),
                                    ),
                                  ),
                                ]),
                                if (!l.isPreview) ...[
                                  const SizedBox(height: 8),
                                  AgroButton(
                                    label: l.featured ? 'Destacada: cambiar o quitar' : 'Destacar publicación',
                                    icon: Icons.star_rounded,
                                    tone: ButtonTone.light,
                                    height: 44,
                                    onTap: _featureAction,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        // Dueño: pagar para destacar (solo cuando la venta de destacados esté abierta).
                        if (isMe && !l.isPreview && (ref.watch(featuredSalesEnabledProvider).value ?? false)) ...[
                          const SizedBox(height: 12),
                          AgroButton(
                            label: l.featured ? 'Alargar destacado' : 'Destacar mi publicación',
                            icon: Icons.star_rounded,
                            tone: ButtonTone.lime,
                            onTap: () => showFeatureOfferSheet(context, listingId: l.id, listingTitle: l.title),
                          ),
                        ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final type = catalog.type(l.productTypeId);
    final top = MediaQuery.of(context).padding.top;
    final auth = ref.watch(authProvider);
    final isMe = auth?.id.toString() == l.seller.id;
    final canModerate = (auth?.canModerate ?? false) && !isMe;
    final bar = _bottomBar(isMe: isMe, canModerate: canModerate);

    if (isWide(context)) return _wideLayout(type: type, isMe: isMe, canModerate: canModerate, bar: bar);

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 380 + top,
                  child: _galleryView(counterBottom: 44),
                ),
              ),
              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -28),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(21)),
                    ),
                    padding: EdgeInsets.fromLTRB(20, 24, 20, bar == null ? 40 : 140),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ..._infoChildren(type: type, isMe: isMe, canModerate: canModerate),
                        if (!l.isPreview) ...[
                          const SizedBox(height: 28),
                          _Recommended(listingId: l.id),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Barra superior flotante
          Positioned(
            top: top + 8,
            left: 16,
            right: 16,
            child: Row(
              children: [
                CircleIconButton(icon: Icons.arrow_back_rounded, onTap: () => context.pop()),
                const Spacer(),
                CircleIconButton(icon: Icons.ios_share_rounded, onTap: _copySummary),
                // Una publicación que aún no es pública no se puede guardar en favoritos.
                if (!l.isPreview) ...[
                  const SizedBox(width: 10),
                  FavoriteButton(listingId: l.id, size: 46),
                ],
              ],
            ),
          ),
          // 9 y 10. Contactar / Hacer oferta (o las acciones de dueño / moderador en vista previa)
          if (bar != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  boxShadow: [
                    BoxShadow(color: AppColors.ink.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, -2)),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: bar,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Computadora: fotos grandes a la izquierda, datos y botones a la derecha y
  /// recomendados abajo a todo lo ancho.
  Widget _wideLayout({required ProductType type, required bool isMe, required bool canModerate, Widget? bar}) {
    final pad = pagePadding(context, max: 1320);
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 16),
                child: Row(
                  children: [
                    CircleIconButton(icon: Icons.arrow_back_rounded, onTap: () => context.pop()),
                    const Spacer(),
                    CircleIconButton(icon: Icons.ios_share_rounded, onTap: _copySummary),
                    if (!l.isPreview) ...[
                      const SizedBox(width: 10),
                      FavoriteButton(listingId: l.id, size: 46),
                    ],
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: AspectRatio(aspectRatio: 4 / 3, child: _galleryView(counterBottom: 16)),
                      ),
                    ),
                    const SizedBox(width: 36),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: _infoChildren(
                          type: type,
                          isMe: isMe,
                          canModerate: canModerate,
                          inlineBar: bar == null
                              ? null
                              : Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppColors.line),
                                  ),
                                  child: bar,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!l.isPreview)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 40, pad, 48),
                  child: _Recommended(listingId: l.id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Aviso de "vista previa": la publicación todavía no es pública. Lo ven su dueño y los moderadores.
class _PreviewBanner extends StatelessWidget {
  const _PreviewBanner({required this.listing, required this.isOwner});

  final Listing listing;
  final bool isOwner;

  (String, String, Color, IconData) get _info => switch (listing.status) {
        ListingStatus.pendingReview => (
            'Vista previa · En revisión',
            isOwner
                ? 'Así la verán los compradores en cuanto un moderador la apruebe.'
                : 'Todavía no es pública. Revísala y decide si se aprueba.',
            AppColors.honey,
            Icons.hourglass_top_rounded,
          ),
        ListingStatus.draft => (
            'Vista previa · Borrador',
            'Nadie la ve todavía. Envíala a revisión para publicarla.',
            AppColors.honey,
            Icons.edit_note_rounded,
          ),
        ListingStatus.rejected => (
            'Rechazada',
            'Corrige lo que indica el moderador y reenvíala para que se revise otra vez.',
            AppColors.danger,
            Icons.block_rounded,
          ),
        ListingStatus.suspended => (
            'Suspendida',
            'No se muestra a los compradores. Corrígela y reenvíala para que se revise otra vez.',
            AppColors.danger,
            Icons.pause_circle_outline_rounded,
          ),
        ListingStatus.archived => (
            'Archivada',
            'Ya no se muestra a los compradores.',
            AppColors.muted,
            Icons.inventory_2_outlined,
          ),
        ListingStatus.expired => (
            'Vencida',
            'Pasó su vigencia y ya no se muestra a los compradores.',
            AppColors.muted,
            Icons.event_busy_rounded,
          ),
        ListingStatus.sold => (
            'Vendida',
            'Ya no se muestra a los compradores.',
            AppColors.muted,
            Icons.sell_outlined,
          ),
        ListingStatus.published => ('', '', AppColors.muted, Icons.info_outline_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final (title, message, color, icon) = _info;
    final note = listing.moderationNote;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.title),
                const SizedBox(height: 2),
                Text(message, style: AppText.muted.copyWith(fontSize: 12.5)),
                if (isOwner && note != null) ...[
                  const SizedBox(height: 8),
                  Text('Motivo: $note', style: AppText.label.copyWith(color: AppColors.danger, fontWeight: FontWeight.w500)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyFacts extends StatelessWidget {
  const _KeyFacts({required this.listing, required this.type});
  final Listing listing;
  final ProductType type;

  @override
  Widget build(BuildContext context) {
    final facts = <(String, String)>[
      ('Disponible', '${listing.quantity.toStringAsFixed(0)} ${listing.unit}'),
      ('Venta', listing.isLot ? 'Por lote' : 'Individual'),
      for (final a in listing.attributes.take(4))
        if (type.attribute(a.key) case final def?)
          (def.label, def.unit == null ? a.value : '${a.value} ${def.unit}'),
    ];
    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: facts.length,
        separatorBuilder: (context, i) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final (label, value) = facts[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppColors.line, width: 1.2)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label.toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5)),
                const SizedBox(height: 4),
                Text(value, style: AppText.title),
              ],
            ),
          );
        },
      ),
    );
  }
}

(IconData, Color, String) trustStyle(VerificationLevel v) => switch (v) {
      VerificationLevel.declared => (Icons.person_outline_rounded, AppColors.muted, 'Declarado por el vendedor'),
      VerificationLevel.documented => (Icons.description_outlined, AppColors.sky, 'Verificado con documento'),
      VerificationLevel.professional => (Icons.verified_rounded, AppColors.success, 'Verificado por profesional'),
    };

class _TrustLegend extends StatelessWidget {
  const _TrustLegend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final v in VerificationLevel.values)
          Builder(builder: (context) {
            final (icon, color, label) = trustStyle(v);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(label, style: AppText.muted.copyWith(fontSize: 11)),
              ],
            );
          }),
      ],
    );
  }
}

class _SpecSheet extends StatelessWidget {
  const _SpecSheet({required this.listing, required this.type, required this.expanded});

  final Listing listing;
  final ProductType type;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final values = expanded ? listing.attributes : listing.attributes.take(6).toList();
    final groups = <AttributeGroup, List<ListingAttributeValue>>{};
    for (final v in values) {
      final def = type.attribute(v.key);
      if (def == null) continue;
      groups.putIfAbsent(def.group, () => []).add(v);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line, width: 1.2)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(entry.key.label.toUpperCase(), style: AppText.overline),
            ),
            for (final v in entry.value) _SpecRow(def: type.attribute(v.key)!, value: v),
          ],
        ],
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.def, required this.value});
  final AttributeDef def;
  final ListingAttributeValue value;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = trustStyle(value.verification);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cream, width: 1.5)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(def.label, style: AppText.muted)),
          Flexible(
            child: Text(
              def.unit == null ? value.value : '${value.value} ${def.unit}',
              style: AppText.bodyStrong,
              textAlign: TextAlign.right,
            ),
          ),
          if (value.verification != VerificationLevel.declared) ...[
            const SizedBox(width: 8),
            Tooltip(message: label, child: Icon(icon, size: 16, color: color)),
          ],
        ],
      ),
    );
  }
}

class _Documents extends StatelessWidget {
  const _Documents({required this.listing});
  final Listing listing;

  (String, Color, IconData) _style(DocumentStatus s) => switch (s) {
        DocumentStatus.pending => ('Pendiente', AppColors.honey, Icons.schedule_rounded),
        DocumentStatus.verified => ('Verificado', AppColors.success, Icons.check_circle_rounded),
        DocumentStatus.rejected => ('Rechazado', AppColors.danger, Icons.cancel_rounded),
        DocumentStatus.expired => ('Vencido', AppColors.danger, Icons.event_busy_rounded),
        DocumentStatus.notApplicable => ('No aplica', AppColors.muted, Icons.remove_circle_outline_rounded),
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Documentación', style: AppText.h3),
        const SizedBox(height: 10),
        if (listing.documents.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppColors.line, width: 1.2)),
            child: const Text('El vendedor no ha subido documentos.', style: AppText.muted),
          )
        else
          for (final d in listing.documents)
            Builder(builder: (context) {
              final (label, color, icon) = _style(d.status);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppColors.line, width: 1.2)),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name, style: AppText.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
                          if (d.note != null) Text(d.note!, style: AppText.muted.copyWith(fontSize: 11.5)),
                        ],
                      ),
                    ),
                    StatusPill(label: label, color: color),
                    // Cualquiera puede abrir el documento para corroborarlo (enlace temporal).
                    if (d.url != null)
                      IconButton(
                        tooltip: 'Abrir documento',
                        icon: const Icon(Icons.open_in_new_rounded, size: 20, color: AppColors.forest),
                        onPressed: () => openDocumentUrl(context, d.url!),
                      ),
                  ],
                ),
              );
            }),
        const SizedBox(height: 4),
        const Text(
          'Un documento subido no se considera válido hasta que un verificador lo revisa. '
          'Los requisitos oficiales se consultan en la fuente (p. ej. SENASICA).',
          style: TextStyle(fontFamily: AppText.body, fontSize: 11.5, color: AppColors.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _SellerCard extends StatelessWidget {
  const _SellerCard({required this.seller});
  final Seller seller;

  @override
  Widget build(BuildContext context) {
    final s = seller;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.push('/users/${s.id}'),
            child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.lime,
                child: Text(s.initials, style: AppText.h3.copyWith(fontSize: 17)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.name,
                            style: AppText.title.copyWith(color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (s.verified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified_rounded, color: AppColors.lime, size: 17),
                        ],
                      ],
                    ),
                    Text(
                      'En AgroLink desde ${s.memberSince}',
                      style: AppText.muted.copyWith(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white54),
            ],
          ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _Metric(value: '${s.completedOps}', label: 'Operaciones'),
              _Metric(value: s.responseTime ?? 'Sin datos', label: 'Respuesta'),
              _Metric(
                value: s.accuracy + s.fulfillment + s.communication == 0
                    ? 'Nuevo'
                    : ((s.accuracy + s.fulfillment + s.communication) / 3).toStringAsFixed(1),
                label: 'Calificación',
              ),
            ],
          ),
          const SizedBox(height: 16),
          _RatingBar(label: 'Exactitud', value: s.accuracy),
          _RatingBar(label: 'Cumplimiento', value: s.fulfillment),
          _RatingBar(label: 'Comunicación', value: s.communication),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/users/${s.id}'),
                  icon: const Icon(Icons.storefront_outlined, color: AppColors.lime, size: 18),
                  label: Text('Ver perfil', style: AppText.label.copyWith(color: AppColors.lime)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/sellers/${s.id}'),
                  icon: const Icon(Icons.star_outline_rounded, color: AppColors.lime, size: 18),
                  label: Text('Reseñas', style: AppText.label.copyWith(color: AppColors.lime)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: AppText.h3.copyWith(color: AppColors.lime)),
          Text(label, style: AppText.muted.copyWith(color: Colors.white54, fontSize: 11)),
        ],
      ),
    );
  }
}

class _RatingBar extends StatelessWidget {
  const _RatingBar({required this.label, required this.value});
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 104,
            child: Text(label, style: AppText.muted.copyWith(color: Colors.white70, fontSize: 12)),
          ),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value / 5),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 7,
                  backgroundColor: Colors.white12,
                  valueColor: const AlwaysStoppedAnimation(AppColors.lime),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(value.toStringAsFixed(1), style: AppText.label.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}


/// «Recomendados»: publicaciones parecidas (mismo tipo o categoría) al final del detalle.
class _Recommended extends ConsumerWidget {
  const _Recommended({required this.listingId});

  final String listingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(recommendedProvider(listingId));
    final list = items.value ?? const <Listing>[];
    if (items.hasValue && list.isEmpty) return const SizedBox.shrink();
    final wide = isWide(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Recomendados para ti', style: AppText.h3),
        const SizedBox(height: 4),
        Text('Parecidos a esta publicación', style: AppText.muted),
        const SizedBox(height: 14),
        if (!items.hasValue)
          items.hasError
              ? Text('No pudimos cargar recomendaciones', style: AppText.muted)
              : const Skeleton(height: 220, radius: 18)
        else if (wide)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: listingGridDelegate(context),
            itemCount: list.length,
            itemBuilder: (context, i) => ListingCard(listing: list[i], heroPrefix: 'rec-$listingId'),
          )
        else
          SizedBox(
            height: 270,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (context, i) => const SizedBox(width: 12),
              itemBuilder: (context, i) => SizedBox(
                width: 170,
                child: ListingCard(listing: list[i], heroPrefix: 'rec-$listingId'),
              ),
            ),
          ),
      ],
    );
  }
}
