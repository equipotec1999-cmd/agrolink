import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../data/seller_reviews_repository.dart';

/// Reputación del vendedor: calificación general, desglose, distribución de estrellas y reseñas.
class SellerProfileScreen extends ConsumerStatefulWidget {
  const SellerProfileScreen({super.key, required this.sellerId});
  final String sellerId;

  @override
  ConsumerState<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends ConsumerState<SellerProfileScreen> {
  SellerReputation? _summary;
  final List<SellerReview> _reviews = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _load();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading || (!_hasMore && !reset)) return;
    if (reset) {
      _page = 0;
      _hasMore = true;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await ref.read(sellerReviewsRepositoryProvider).page(widget.sellerId, _page + 1);
      if (!mounted) return;
      setState(() {
        if (reset) _reviews.clear();
        _summary = p.summary;
        _reviews.addAll(p.reviews);
        _page++;
        _hasMore = p.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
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
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Reputación', style: AppText.h1)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: s == null
                  ? (_error != null
                      ? EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: _error!)
                      : const Center(child: CircularProgressIndicator()))
                  : RefreshIndicator(
                      onRefresh: () => _load(reset: true),
                      child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                        children: [
                          _Header(s: s),
                          const SizedBox(height: 14),
                          _Summary(s: s),
                          const SizedBox(height: 20),
                          Text('Reseñas (${s.reviewsCount})', style: AppText.h3),
                          const SizedBox(height: 8),
                          if (_reviews.isEmpty && !_loading)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
                              child: Text(
                                'Todavía no tiene reseñas. Aparecen cuando un comprador completa una compra y lo califica.',
                                style: AppText.muted,
                              ),
                            ),
                          for (final r in _reviews) _ReviewTile(review: r),
                          if (_loading)
                            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
                          if (_error != null && _reviews.isNotEmpty)
                            TextButton(onPressed: _load, child: const Text('Reintentar')),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.s});
  final SellerReputation s;

  String get _initials {
    final parts = s.name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.lime,
            child: Text(_initials, style: AppText.h3.copyWith(fontSize: 18, color: AppColors.ink)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(s.name, style: AppText.h2, overflow: TextOverflow.ellipsis)),
                    if (s.verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified_rounded, color: AppColors.lime, size: 18),
                    ],
                  ],
                ),
                Text(
                  '${s.verified ? 'Vendedor verificado' : 'Vendedor'} · desde ${s.memberSince}',
                  style: AppText.muted.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.s});
  final SellerReputation s;

  @override
  Widget build(BuildContext context) {
    final maxCount = s.distribution.values.fold<int>(0, (a, b) => b > a ? b : a);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line, width: 1.2),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Column(
                  children: [
                    Text(s.reviewsCount == 0 ? '—' : s.average.toStringAsFixed(1),
                        style: AppText.hero.copyWith(fontSize: 42)),
                    StarRow(value: s.average, size: 16),
                    const SizedBox(height: 4),
                    Text('${s.reviewsCount} reseña(s)', style: AppText.muted.copyWith(fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (final n in [5, 4, 3, 2, 1])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            SizedBox(width: 14, child: Text('$n', style: AppText.muted.copyWith(fontSize: 12))),
                            const Icon(Icons.star_rounded, size: 13, color: AppColors.honey),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: maxCount == 0 ? 0 : (s.distribution[n] ?? 0) / maxCount,
                                  minHeight: 7,
                                  backgroundColor: AppColors.line,
                                  valueColor: const AlwaysStoppedAnimation(AppColors.honey),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 22,
                              child: Text('${s.distribution[n] ?? 0}',
                                  textAlign: TextAlign.right, style: AppText.muted.copyWith(fontSize: 11)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 28, color: AppColors.line),
          _Axis(label: 'Exactitud', hint: 'Lo que recibí es lo que ofreció', value: s.accuracy),
          _Axis(label: 'Cumplimiento', hint: 'Entregó a tiempo y como acordamos', value: s.fulfillment),
          _Axis(label: 'Comunicación', hint: 'Respondió y fue claro', value: s.communication),
          const Divider(height: 28, color: AppColors.line),
          Row(
            children: [
              _Stat(value: '${s.completedOps}', label: 'Ventas completadas'),
              _Stat(value: '${s.cancellations}', label: 'Cancelaciones'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Axis extends StatelessWidget {
  const _Axis({required this.label, required this.hint, required this.value});
  final String label;
  final String hint;
  final double value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.bodyStrong),
                  Text(hint, style: AppText.muted.copyWith(fontSize: 11.5)),
                ],
              ),
            ),
            StarRow(value: value, size: 15),
            const SizedBox(width: 8),
            SizedBox(width: 28, child: Text(value.toStringAsFixed(1), style: AppText.label)),
          ],
        ),
      );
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
            Text(label, style: AppText.muted.copyWith(fontSize: 11.5)),
          ],
        ),
      );
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});
  final SellerReview review;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(review.author, style: AppText.bodyStrong)),
                Text(timeAgo(review.createdAt), style: AppText.muted.copyWith(fontSize: 11)),
              ],
            ),
            const SizedBox(height: 4),
            StarRow(value: review.stars, size: 15),
            if ((review.comment ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(review.comment!.trim(), style: AppText.bodyText),
            ],
            const SizedBox(height: 8),
            Text(
              'Exactitud ${review.accuracy} · Cumplimiento ${review.fulfillment} · Comunicación ${review.communication}',
              style: AppText.muted.copyWith(fontSize: 11.5),
            ),
          ],
        ),
      );
}

/// Estrellas de 0 a 5 con medias estrellas.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.value, this.size = 16});
  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              value >= i
                  ? Icons.star_rounded
                  : (value >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
              size: size,
              color: AppColors.honey,
            ),
        ],
      );
}
