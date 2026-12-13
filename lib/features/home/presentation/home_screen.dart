import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/location/current_place.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/agrolink_logo.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../../../shared/widgets/app_tour.dart';
import '../../../shared/widgets/location_coach.dart';
import '../../../shared/widgets/motion.dart';
import '../../notifications/application/notifications_controller.dart';
import '../../../shared/widgets/product_art.dart';
import '../../auth/application/auth_controller.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/catalog.dart';
import '../../listings/application/listing_providers.dart';
import '../../listings/domain/listing.dart';
import '../../listings/presentation/widgets/listing_widgets.dart';
import '../../search/application/search_controller.dart';
import '../../../shared/layout/responsive.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int? _radius = 100;

  @override
  void initState() {
    super.initState();
    // Recorrido de bienvenida (solo la primera vez en este dispositivo).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppTour.maybeStart(context);
    });
  }

  void _openCategory(String id) {
    ref.read(searchFiltersProvider.notifier).setCategory(id);
    context.go('/search');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    final catalog = ref.watch(catalogProvider);
    final feed = ref.watch(feedProvider);
    final pad = pagePadding(context);

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.forest,
        onRefresh: () {
          ref.invalidate(weeklyProvider);
          return ref.refresh(feedProvider.future);
        },
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                  child: _Header(name: user?.firstName ?? 'Productor'),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 22, pad, 0),
                child: const FadeSlideIn(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Del campo,\ndirecto a ti.', style: AppText.hero),
                      SizedBox(height: 10),
                      RusticDivider(width: 110),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 22, pad, 0),
                child: FadeSlideIn(
                  delay: const Duration(milliseconds: 80),
                  child: KeyedSubtree(
                    key: TourKeys.search,
                    child: _SearchLauncher(onTap: () => context.go('/search')),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                key: TourKeys.categories,
                height: 196,
                child: ListView.separated(
                  padding: EdgeInsets.fromLTRB(pad, 22, pad, 0),
                  scrollDirection: Axis.horizontal,
                  itemCount: catalog.categories.length,
                  separatorBuilder: (context, i) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final c = catalog.categories[i];
                    return FadeSlideIn(
                      delay: Duration(milliseconds: 120 + i * 70),
                      child: _CategoryCard(
                        category: c,
                        typeCount: catalog.typesOf(c.id).length,
                        onTap: () => _openCategory(c.id),
                      ),
                    );
                  },
                ),
              ),
            ),
            ...feed.when<List<Widget>>(
              loading: () => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 28, pad, 0),
                    child: Skeleton(height: 230, radius: 20),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 24, pad, 0),
                  sliver: SliverGrid(
                    gridDelegate: listingGridDelegate(context),
                    delegate: SliverChildListDelegate(List.generate(isWide(context) ? 10 : 4, (_) => const Skeleton(radius: 18))),
                  ),
                ),
              ],
              error: (e, _) => [
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.wifi_off_rounded,
                    title: 'Sin conexión',
                    message: 'No pudimos cargar las publicaciones.',
                    action: AgroButton(
                      label: 'Reintentar',
                      expand: false,
                      onTap: () => ref.invalidate(feedProvider),
                    ),
                  ),
                ),
              ],
              data: (listings) {
                final weekly = ref.watch(weeklyProvider).value;
                final featured = weekly?.featured ?? const <Listing>[];
                final topWeek = weekly?.topWeek ?? const <Listing>[];
                final nearby = listings
                    .where((l) => _radius == null || l.location.distanceKm <= _radius!)
                    .toList()
                  ..sort((a, b) => a.location.distanceKm.compareTo(b.location.distanceKm));
                return [
                  // Dos apartados distintos: los pagados y los que se ganaron el lugar.
                  // Así nadie pierde su «Top de la semana» porque alguien pagó.
                  if (featured.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(pad, 28, pad, 14),
                        child: const SectionHeader(title: 'Destacados'),
                      ),
                    ),
                    SliverToBoxAdapter(child: _FeaturedCarousel(listings: featured, catalog: catalog, padding: pad)),
                  ],
                  if (topWeek.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(pad, 28, pad, 4),
                        child: const SectionHeader(title: 'Tops de la semana'),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
                        child: Text(
                          'Se los ganaron por mérito propio: actividad, ventas y buenas reseñas. '
                          'Cambian cada 2 días.',
                          style: AppText.muted.copyWith(fontSize: 12),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(child: _FeaturedCarousel(listings: topWeek, catalog: catalog, padding: pad)),
                  ],
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(pad, 28, pad, 12),
                      child: SectionHeader(
                        title: 'Cerca de ti',
                        action: 'Ver todo',
                        onAction: () => context.go('/search'),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      child: Row(
                        children: [
                          for (final r in const [25, 50, 100, 250, null]) ...[
                            AgroChip(
                              dense: true,
                              label: r == null ? 'Todo México' : '$r km',
                              selected: _radius == r,
                              onTap: () => setState(() => _radius = r),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (nearby.isEmpty)
                    const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.explore_off_rounded,
                        title: 'Nada tan cerca',
                        message: 'Amplía el radio para ver más publicaciones.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
                      sliver: SliverGrid.builder(
                        gridDelegate: listingGridDelegate(context),
                        itemCount: nearby.length,
                        itemBuilder: (context, i) => FadeSlideIn(
                          key: ValueKey('${nearby[i].id}-$_radius'),
                          delay: Duration(milliseconds: 40 * (i % 12)),
                          child: ListingCard(listing: nearby[i], heroPrefix: 'home'),
                        ),
                      ),
                    ),
                ];
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 130)),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.name});
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(notificationsProvider).unread;
    final place = ref.watch(currentPlaceProvider);
    // Si se acaba de dar permiso, el feed recalcula las distancias con la ubicación nueva.
    ref.listen<PlaceStatus>(currentPlaceProvider.select((p) => p.status), (prev, next) {
      final wasMissing = prev != null && prev != PlaceStatus.ready && prev != PlaceStatus.loading;
      if (next == PlaceStatus.ready && wasMissing) ref.invalidate(feedProvider);
    });
    return Row(
      children: [
        const AgroLinkMark(size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hola, $name', style: AppText.title, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              // Ubicación real del teléfono; si falta permiso, tocar la pide. Mientras no esté
              // activa, al abrir la app se señala con un globo para que el usuario la active.
              LocationCoach(
                show: place.status == PlaceStatus.noPermission ||
                    place.status == PlaceStatus.blocked ||
                    place.status == PlaceStatus.serviceOff,
                onActivate: () => ref.read(currentPlaceProvider.notifier).request(),
                child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: place.status == PlaceStatus.ready || place.status == PlaceStatus.loading
                    ? null
                    : () => ref.read(currentPlaceProvider.notifier).request(),
                child: Row(
                  children: [
                    Icon(
                      place.status == PlaceStatus.ready ? Icons.near_me_rounded : Icons.location_disabled_rounded,
                      size: 13,
                      color: place.status == PlaceStatus.ready ? AppColors.forest : AppColors.honey,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        place.text,
                        style: place.status == PlaceStatus.ready || place.status == PlaceStatus.loading
                            ? AppText.muted
                            : AppText.muted.copyWith(color: AppColors.honey, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ],
          ),
        ),
        CircleIconButton(
          icon: Icons.favorite_border_rounded,
          onTap: () => context.push('/favorites'),
        ),
        const SizedBox(width: 10),
        CircleIconButton(
          key: TourKeys.bell,
          icon: Icons.notifications_none_rounded,
          badge: unread > 0,
          onTap: () => context.push('/notifications'),
        ),
      ],
    );
  }
}

class _SearchLauncher extends StatelessWidget {
  const _SearchLauncher({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 18, right: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line, width: 1.2),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: AppColors.text),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Caballos, miel, habanero…',
                style: AppText.muted,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.tune_rounded, color: AppColors.lime, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.typeCount, required this.onTap});

  final AgroCategory category;
  final int typeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Tarjeta tipo "sello": fondo con el acento tenue de la categoría, emblema
    // oficial al centro teñido del tono profundo, rótulo en serif debajo.
    final p = paletteFor(category.id);
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 136,
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        decoration: BoxDecoration(
          color: p.soft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.strong.withValues(alpha: 0.55), width: 1.2),
        ),
        child: Column(
          children: [
            Expanded(
              child: hasCategoryEmblem(category.id)
                  ? CategoryEmblem(categoryId: category.id, height: 110, color: p.deep)
                  : CategoryGlyph(value: category.emoji, size: 56, color: p.deep),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(category.name, style: AppText.h3.copyWith(fontSize: 13.5, color: p.deep)),
            ),
            const SizedBox(height: 2),
            Text('$typeCount tipos', style: AppText.muted.copyWith(fontSize: 11.5)),
          ],
        ),
      ),
    );
  }
}

class _FeaturedCarousel extends StatefulWidget {
  const _FeaturedCarousel({required this.listings, required this.catalog, this.padding = 20});

  final List<Listing> listings;
  final Catalog catalog;
  final double padding;

  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel> {
  final _controller = PageController(viewportFraction: 0.86);
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() => _page = _controller.page ?? 0));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.listings.isEmpty) return const SizedBox.shrink();
    // En computadora: tarjetas lado a lado en una fila que se desliza (o se arrastra con el mouse).
    if (isWide(context)) {
      return SizedBox(
        height: 280,
        child: ListView.separated(
          padding: EdgeInsets.symmetric(horizontal: widget.padding),
          scrollDirection: Axis.horizontal,
          itemCount: widget.listings.length,
          separatorBuilder: (context, i) => const SizedBox(width: 16),
          itemBuilder: (context, i) {
            final l = widget.listings[i];
            return SizedBox(
              width: 460,
              child: _FeaturedCard(listing: l, typeName: widget.catalog.type(l.productTypeId).name),
            );
          },
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.listings.length,
            itemBuilder: (context, i) {
              final delta = math.min(1.0, (i - _page).abs());
              final l = widget.listings[i];
              return Transform.scale(
                scale: 1 - delta * 0.07,
                child: Opacity(
                  opacity: 1 - delta * 0.35,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: _FeaturedCard(
                      listing: l,
                      typeName: widget.catalog.type(l.productTypeId).name,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.listings.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _page.round() == i ? 22 : 7,
                height: 3,
                decoration: BoxDecoration(
                  color: _page.round() == i ? AppColors.text : AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.listing, required this.typeName});

  final Listing listing;
  final String typeName;

  @override
  Widget build(BuildContext context) {
    final tag = 'featured-${listing.id}';
    return Pressable(
      scale: 0.98,
      onTap: () => context.push('/listing/${listing.id}?hero=$tag'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Antes aquí se dibujaba `listing.cover` como TEXTO a 110px: con datos
            // reales eso es la URL de la foto. Ahora la foto real (o el arte de
            // respaldo si no tiene) se muestra como en el resto de tarjetas.
            ProductArt(
              emoji: listing.placeholderEmoji,
              imageUrl: listing.hasRealPhotos ? listing.cover : null,
              colorKey: listing.categoryId,
              radius: 20,
              emojiSize: 96,
              heroTag: tag,
              variant: 1,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xD91E2420)],
                  stops: [0.35, 1],
                ),
              ),
            ),
            Positioned(
              top: 14,
              left: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(8)),
                child: Row(
                  children: [
                    Icon(
                      listing.meritPick ? Icons.local_fire_department_outlined : Icons.workspace_premium_outlined,
                      size: 14,
                      color: AppColors.lime,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      listing.meritPick ? 'Top de la semana' : 'Destacado',
                      style: AppText.label.copyWith(color: AppColors.bone, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(top: 12, right: 12, child: FavoriteButton(listingId: listing.id)),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    typeName.toUpperCase(),
                    style: AppText.overline.copyWith(color: AppColors.lime),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.h3.copyWith(color: AppColors.bone),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      PriceText(listing, size: 19, color: AppColors.bone),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: LocationLine(listing, color: Colors.white70),
                        ),
                      ),
                    ],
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
