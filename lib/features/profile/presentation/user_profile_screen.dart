import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/layout/responsive.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/motion.dart';
import '../../auth/application/auth_controller.dart';
import '../../listings/application/listing_providers.dart';
import '../../listings/presentation/widgets/listing_widgets.dart';
import '../../featured/data/featured_repository.dart';
import '../../featured/presentation/featured_sheets.dart';
import '../data/public_profile_repository.dart';

/// Perfil público de un usuario: quién es, su reputación y sus publicaciones activas.
class UserProfileScreen extends ConsumerWidget {
  const UserProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(publicProfileProvider(userId));
    final listings = ref.watch(sellerListingsProvider(userId));
    final pad = pagePadding(context);

    Future<void> refresh() async {
      ref.invalidate(publicProfileProvider(userId));
      ref.invalidate(sellerListingsProvider(userId));
      await ref.read(sellerListingsProvider(userId).future);
    }

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad - 8, 8, pad, 8),
                  child: Row(
                    children: [
                      CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Perfil', style: AppText.h1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                  child: profile.when(
                    loading: () => const Skeleton(height: 190, radius: 20),
                    error: (e, _) => EmptyState(
                      icon: Icons.person_off_outlined,
                      title: 'Perfil no disponible',
                      message: e is ApiException && e.statusCode == 404
                          ? 'Esta cuenta ya no está disponible.'
                          : 'No pudimos cargar el perfil.',
                    ),
                    data: (p) => _ProfileHeader(profile: p),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 26, pad, 12),
                  child: Text(
                    listings.hasValue ? 'Publicaciones (${listings.value!.length})' : 'Publicaciones',
                    style: AppText.h3,
                  ),
                ),
              ),
              ...listings.when<List<Widget>>(
                loading: () => [
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverGrid(
                      gridDelegate: listingGridDelegate(context),
                      delegate: SliverChildListDelegate(List.generate(4, (_) => const Skeleton(radius: 18))),
                    ),
                  ),
                ],
                error: (e, _) => [
                  const SliverToBoxAdapter(
                    child: EmptyState(icon: Icons.wifi_off_rounded, title: 'Sin conexión', message: 'No pudimos cargar sus publicaciones.'),
                  ),
                ],
                data: (list) => [
                  if (list.isEmpty)
                    const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.storefront_outlined,
                        title: 'Sin publicaciones activas',
                        message: 'Cuando publique algo aparecerá aquí.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      sliver: SliverGrid.builder(
                        gridDelegate: listingGridDelegate(context),
                        itemCount: list.length,
                        itemBuilder: (context, i) => ListingCard(listing: list[i], heroPrefix: 'user-$userId'),
                      ),
                    ),
                ],
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 48)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({required this.profile});

  final PublicProfile profile;

  Future<void> _featureProfile(BuildContext context, WidgetRef ref) async {
    final days = await askFeatureDays(
      context,
      title: profile.featured ? 'Perfil destacado' : 'Destacar perfil',
      canRemove: profile.featured,
    );
    if (days == null || !context.mounted) return;
    final repo = ref.read(featuredRepositoryProvider);
    try {
      if (days == 0) {
        await repo.unfeatureUser(profile.id);
      } else {
        await repo.featureUser(profile.id, days);
      }
      ref.invalidate(publicProfileProvider(profile.id));
      if (context.mounted) {
        showAgroSnack(context, days == 0 ? 'Perfil sin destacar' : 'Perfil destacado por $days día${days == 1 ? '' : 's'}', emoji: '⭐');
      }
    } on ApiException catch (e) {
      if (context.mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final me = ref.watch(authProvider);
    final isMe = me?.id.toString() == p.id;
    final canModerate = (me?.canModerate ?? false) && !isMe;
    final salesOpen = ref.watch(featuredSalesEnabledProvider).value ?? false;
    final wide = isWide(context);

    final avatar = CircleAvatar(
      radius: wide ? 46 : 34,
      backgroundColor: AppColors.lime,
      foregroundImage: p.avatarUrl == null ? null : NetworkImage(p.avatarUrl!),
      child: Text(p.initials, style: AppText.h2.copyWith(color: AppColors.ink)),
    );

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                p.name,
                style: AppText.h2.copyWith(color: AppColors.bone),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (p.verified) ...[
              const SizedBox(width: 6),
              const Icon(Icons.verified_rounded, color: AppColors.lime, size: 20),
            ],
            if (p.featured) ...[
              const SizedBox(width: 8),
              const FeaturedTag(small: true),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [
            p.verified ? 'Vendedor verificado' : 'Miembro de AgroLink',
            if (p.memberSince != null) 'desde ${p.memberSince}',
          ].join(' · '),
          style: AppText.muted.copyWith(color: AppColors.bone.withValues(alpha: 0.65)),
        ),
        if (p.place.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 15, color: AppColors.leaf),
              const SizedBox(width: 4),
              Flexible(
                child: Text(p.place, style: AppText.bodyText.copyWith(color: AppColors.bone.withValues(alpha: 0.8))),
              ),
            ],
          ),
        ],
      ],
    );

    final stats = Row(
      children: [
        _Stat(value: '${p.listingsCount}', label: 'Publicaciones'),
        _Stat(value: '${p.completedOps}', label: 'Ventas'),
        _Stat(value: p.reviewsCount == 0 ? 'Nuevo' : p.average.toStringAsFixed(1), label: '${p.reviewsCount} reseña(s)'),
      ],
    );

    final actions = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        OutlinedButton.icon(
          onPressed: () => context.push('/sellers/${p.id}'),
          icon: const Icon(Icons.star_outline_rounded, color: AppColors.lime, size: 18),
          label: Text('Reseñas y reputación', style: AppText.label.copyWith(color: AppColors.lime)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Colors.white24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (canModerate)
          OutlinedButton.icon(
            onPressed: () => _featureProfile(context, ref),
            icon: const Icon(Icons.star_rounded, color: AppColors.honey, size: 18),
            label: Text(p.featured ? 'Destacado: cambiar o quitar' : 'Destacar perfil',
                style: AppText.label.copyWith(color: AppColors.honey)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.white24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        if (isMe && salesOpen)
          OutlinedButton.icon(
            onPressed: () => showFeatureOfferSheet(context),
            icon: const Icon(Icons.star_rounded, color: AppColors.honey, size: 18),
            label: Text(p.featured ? 'Alargar destacado' : 'Destacar mi perfil', style: AppText.label.copyWith(color: AppColors.honey)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.white24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        if (isMe)
          OutlinedButton.icon(
            onPressed: () => context.push('/profile/edit'),
            icon: const Icon(Icons.edit_outlined, color: AppColors.bone, size: 18),
            label: Text('Editar mi perfil', style: AppText.label.copyWith(color: AppColors.bone)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.white24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
      ],
    );

    return Container(
      padding: EdgeInsets.all(wide ? 28 : 20),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(21)),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                avatar,
                const SizedBox(width: 22),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      identity,
                      if (p.bio != null) ...[
                        const SizedBox(height: 12),
                        Text(p.bio!, style: AppText.bodyText.copyWith(color: AppColors.bone)),
                      ],
                      const SizedBox(height: 16),
                      actions,
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(flex: 4, child: stats),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    avatar,
                    const SizedBox(width: 14),
                    Expanded(child: identity),
                  ],
                ),
                if (p.bio != null) ...[
                  const SizedBox(height: 14),
                  Text(p.bio!, style: AppText.bodyText.copyWith(color: AppColors.bone)),
                ],
                const SizedBox(height: 18),
                stats,
                const SizedBox(height: 16),
                actions,
              ],
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Text(value, style: AppText.h3.copyWith(color: AppColors.lime)),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.muted.copyWith(fontSize: 11.5, color: AppColors.bone.withValues(alpha: 0.6)),
            ),
          ],
        ),
      );
}
