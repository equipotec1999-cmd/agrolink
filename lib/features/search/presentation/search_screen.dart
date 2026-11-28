import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/motion.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../saved_searches/data/saved_searches_repository.dart';
import '../../listings/presentation/widgets/listing_widgets.dart';
import '../application/search_controller.dart';
import '../domain/search_filters.dart';
import 'filter_sheet.dart';
import '../../../shared/layout/responsive.dart';
import '../../featured/presentation/featured_sheets.dart';
import '../data/user_search_repository.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _query =
      TextEditingController(text: ref.read(searchFiltersProvider).query);

  bool _profiles = false;

  /// Resultados de perfiles: destacados y verificados primero (lo ordena la API).
  List<Widget> _profileSlivers(double pad, String query) {
    final results = ref.watch(userSearchProvider(query.trim()));
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 18, pad, 8),
          child: Text(
            query.trim().isEmpty ? 'Vendedores' : (results.hasValue ? '${results.value!.length} perfiles' : 'Buscando…'),
            style: AppText.h3,
          ),
        ),
      ),
      results.when<Widget>(
        skipLoadingOnReload: true,
        loading: () => const SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        ),
        error: (e, _) => const SliverToBoxAdapter(
          child: EmptyState(icon: Icons.wifi_off_rounded, title: 'Error de conexión', message: 'Intenta de nuevo.'),
        ),
        data: (list) => list.isEmpty
            ? const SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.person_search_outlined,
                  title: 'Sin perfiles',
                  message: 'Prueba con otro nombre o apellido.',
                ),
              )
            : SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 520,
                    mainAxisExtent: 84,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _ProfileTile(user: list[i]),
                ),
              ),
      ),
    ];
  }

  static const _examples = [
    'caballos cuarto de milla menores de 8 años',
    'borregos de engorda de 35 a 50 kg',
    'chile habanero más de 500 kg',
    'miel multifloral por mayoreo',
  ];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _setQuery(String q) {
    _query.text = q;
    _query.selection = TextSelection.collapsed(offset: q.length);
    ref.read(searchFiltersProvider.notifier).setQuery(q);
  }

  Future<void> _saveSearch(SearchFilters filters) async {
    if (ref.read(authProvider) == null) {
      showAgroSnack(context, 'Inicia sesión para guardar búsquedas', emoji: '🔒');
      return;
    }
    final controller = TextEditingController(text: filters.query.trim());
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Guardar búsqueda'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(hintText: 'Nombre (ej. Borregos de engorda)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(d).pop(controller.text.trim()), child: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.length < 2 || !mounted) return;
    try {
      await ref.read(savedSearchesRepositoryProvider).save(name, filters);
      ref.invalidate(savedSearchesProvider);
      if (mounted) showAgroSnack(context, 'Búsqueda guardada', emoji: '🔖');
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = pagePadding(context);
    final filters = ref.watch(searchFiltersProvider);
    final parsed = ref.watch(parsedQueryProvider);
    final results = ref.watch(searchResultsProvider);
    final catalog = ref.watch(catalogProvider);
    final ctrl = ref.read(searchFiltersProvider.notifier);

    // Si los filtros cambian desde fuera (p. ej. al abrir una búsqueda guardada), el cuadro de texto los refleja.
    ref.listen(searchFiltersProvider.select((f) => f.query), (_, q) {
      if (_query.text != q) {
        _query.text = q;
        _query.selection = TextSelection.collapsed(offset: q.length);
      }
    });

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 14),
                child: Text('Buscar', style: AppText.h1),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _query,
                        onChanged: ctrl.setQuery,
                        textInputAction: TextInputAction.search,
                        style: AppText.bodyStrong,
                        decoration: InputDecoration(
                          hintText: 'Escribe como hablas: “borregos de 35 a 50 kg”',
                          hintStyle: AppText.muted.copyWith(fontSize: 12.5),
                          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.text),
                          suffixIcon: filters.query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                                  onPressed: () => _setQuery(''),
                                ),
                          filled: true,
                          fillColor: AppColors.surface,
                          contentPadding: const EdgeInsets.symmetric(vertical: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Pressable(
                      onTap: () => showFilterSheet(context),
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(20)),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Icon(Icons.tune_rounded, color: AppColors.lime),
                            if (filters.activeCount > 0)
                              Positioned(
                                top: 9,
                                right: 9,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                                  child: Text('${filters.activeCount}', style: AppText.label.copyWith(fontSize: 10, color: AppColors.ink)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // ¿Qué buscar? Publicaciones o perfiles de vendedores.
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                child: Row(
                  children: [
                    AgroChip(
                      dense: true,
                      label: 'Publicaciones',
                      selected: !_profiles,
                      onTap: () => setState(() => _profiles = false),
                    ),
                    const SizedBox(width: 8),
                    AgroChip(
                      dense: true,
                      label: 'Perfiles',
                      selected: _profiles,
                      onTap: () => setState(() => _profiles = true),
                    ),
                  ],
                ),
              ),
            ),
            if (_profiles)
              ..._profileSlivers(pad, filters.query)
            else ...[
            // Interpretación de la búsqueda en lenguaje natural
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                child: parsed.chips.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.forest),
                            Text('Entendimos:', style: AppText.label.copyWith(color: AppColors.forest)),
                            for (final c in parsed.chips)
                              StatusPill(label: c, color: AppColors.forest),
                          ],
                        ),
                      ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 4),
                child: Row(
                  children: [
                    AgroChip(
                      label: 'Todo',
                      selected: filters.categoryId == null,
                      onTap: () => ctrl.setCategory(null),
                    ),
                    for (final c in catalog.categories) ...[
                      const SizedBox(width: 8),
                      AgroChip(
                        label: c.name,
                        emoji: c.emoji,
                        selected: filters.categoryId == c.id,
                        onTap: () => ctrl.setCategory(c.id),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (filters.query.trim().isNotEmpty || filters.activeCount > 0 || filters.categoryId != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad - 6, 4, pad - 6, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _saveSearch(filters),
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('Guardar búsqueda'),
                    ),
                  ),
                ),
              ),
            if (filters.query.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('PRUEBA BUSCAR', style: AppText.overline),
                      const SizedBox(height: 8),
                      for (final e in _examples)
                        Pressable(
                          scale: 0.98,
                          onTap: () => _setQuery(e),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                const Icon(Icons.north_west_rounded, size: 16, color: AppColors.muted),
                                const SizedBox(width: 10),
                                Expanded(child: Text(e, style: AppText.bodyStrong.copyWith(fontSize: 13.5))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 18, pad - 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        results.hasValue ? '${results.value!.length} resultados' : 'Buscando…',
                        style: AppText.h3,
                      ),
                    ),
                    PopupMenuButton<SortOption>(
                      initialValue: filters.sort,
                      onSelected: ctrl.setSort,
                      color: AppColors.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      itemBuilder: (context) => [
                        for (final s in SortOption.values)
                          PopupMenuItem(value: s, child: Text(s.label, style: AppText.bodyStrong)),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            const Icon(Icons.swap_vert_rounded, size: 18, color: AppColors.forest),
                            const SizedBox(width: 4),
                            Text(filters.sort.label, style: AppText.label.copyWith(color: AppColors.forest)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            results.when<Widget>(
              skipLoadingOnReload: true,
              loading: () => SliverList.separated(
                itemCount: 4,
                separatorBuilder: (context, i) => const SizedBox(height: 12),
                itemBuilder: (context, i) => const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Skeleton(height: 124, radius: 16),
                ),
              ),
              error: (e, _) => const SliverToBoxAdapter(
                child: EmptyState(icon: Icons.wifi_off_rounded, title: 'Error de conexión', message: 'Intenta de nuevo.'),
              ),
              data: (list) => list.isEmpty
                  ? SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.grass_rounded,
                        title: 'Sin resultados',
                        message: 'Prueba con menos filtros o guarda la búsqueda para recibir una alerta.',
                        action: AgroButton(
                          label: 'Crear alerta',
                          icon: Icons.notifications_active_outlined,
                          expand: false,
                          tone: ButtonTone.lime,
                          onTap: () => showAgroSnack(context, 'Te avisaremos cuando aparezca algo compatible', emoji: '🔔'),
                        ),
                      ),
                    )
                  : isWide(context)
                      // Computadora: resultados en cuadrícula de tarjetas.
                      ? SliverPadding(
                          padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
                          sliver: SliverGrid.builder(
                            gridDelegate: listingGridDelegate(context),
                            itemCount: list.length,
                            itemBuilder: (context, i) => ListingCard(listing: list[i], heroPrefix: 'search'),
                          ),
                        )
                      : SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      sliver: SliverList.separated(
                        itemCount: list.length,
                        separatorBuilder: (context, i) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => FadeSlideIn(
                          key: ValueKey('s-${list[i].id}'),
                          delay: Duration(milliseconds: 35 * i),
                          child: ListingTile(
                            listing: list[i],
                            heroPrefix: 'search',
                            typeName: catalog.type(list[i].productTypeId).name,
                          ),
                        ),
                      ),
                    ),
            ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 130)),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.user});

  final UserSearchResult user;

  @override
  Widget build(BuildContext context) {
    final u = user;
    return Pressable(
      scale: 0.98,
      onTap: () => context.push('/users/${u.id}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: u.featured ? AppColors.honey : AppColors.line, width: 1.2),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.lime,
              foregroundImage: u.avatarUrl == null ? null : NetworkImage(u.avatarUrl!),
              child: Text(u.initials, style: AppText.title.copyWith(color: AppColors.ink)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(u.name, style: AppText.title, overflow: TextOverflow.ellipsis)),
                      if (u.verified) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.verified_rounded, size: 16, color: AppColors.forest),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (u.place.isNotEmpty) u.place,
                      '${u.listingsCount} publicaci${u.listingsCount == 1 ? 'ón' : 'ones'}',
                    ].join(' · '),
                    style: AppText.muted.copyWith(fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (u.featured) const FeaturedTag(small: true) else const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
