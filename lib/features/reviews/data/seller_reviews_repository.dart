import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Reputación pública de un vendedor (GET /sellers/{id}/reviews).
class SellerReputation {
  const SellerReputation({
    required this.id,
    required this.name,
    required this.verified,
    required this.memberSince,
    required this.completedOps,
    required this.cancellations,
    required this.reviewsCount,
    required this.average,
    required this.accuracy,
    required this.fulfillment,
    required this.communication,
    required this.distribution,
  });

  final String id;
  final String name;
  final bool verified;
  final int memberSince;
  final int completedOps;
  final int cancellations;
  final int reviewsCount;
  final double average;
  final double accuracy;
  final double fulfillment;
  final double communication;

  /// estrellas (5..1) → cuántas reseñas.
  final Map<int, int> distribution;
}

class SellerReview {
  const SellerReview({
    required this.id,
    required this.author,
    required this.stars,
    required this.accuracy,
    required this.fulfillment,
    required this.communication,
    required this.createdAt,
    this.comment,
  });

  final String id;
  final String author;
  final double stars;
  final int accuracy;
  final int fulfillment;
  final int communication;
  final String? comment;
  final DateTime createdAt;
}

class SellerReviewsPage {
  const SellerReviewsPage({required this.summary, required this.reviews, required this.hasMore});
  final SellerReputation summary;
  final List<SellerReview> reviews;
  final bool hasMore;
}

class SellerReviewsRepository {
  SellerReviewsRepository(this._client);
  final ApiClient _client;

  Future<SellerReviewsPage> page(String sellerId, int page) async {
    final json = await _client.get('/sellers/$sellerId/reviews', query: {'page': '$page'}) as Map<String, dynamic>;
    final s = json['summary'] as Map<String, dynamic>;
    final dist = (s['distribution'] as Map<String, dynamic>? ?? const {});
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    double d(Object? v) => double.tryParse('$v') ?? 0;
    int i(Object? v) => int.tryParse('$v') ?? 0;

    return SellerReviewsPage(
      summary: SellerReputation(
        id: '${s['id']}',
        name: s['name'] as String? ?? '',
        verified: s['is_verified'] == true,
        memberSince: i(s['member_since']),
        completedOps: i(s['completed_operations']),
        cancellations: i(s['cancellations']),
        reviewsCount: i(s['reviews_count']),
        average: d(s['average']),
        accuracy: d(s['accuracy']),
        fulfillment: d(s['fulfillment']),
        communication: d(s['communication']),
        distribution: {for (final n in [5, 4, 3, 2, 1]) n: i(dist['$n'])},
      ),
      reviews: ((json['data'] as List<dynamic>?) ?? const []).map((raw) {
        final r = raw as Map<String, dynamic>;
        return SellerReview(
          id: '${r['id']}',
          author: r['author'] as String? ?? 'Usuario',
          stars: d(r['stars']),
          accuracy: i(r['accuracy']),
          fulfillment: i(r['fulfillment']),
          communication: i(r['communication']),
          comment: r['comment'] as String?,
          createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
        );
      }).toList(),
      hasMore: i(meta['current_page']) < i(meta['last_page']),
    );
  }
}

final sellerReviewsRepositoryProvider = Provider<SellerReviewsRepository>(
  (ref) => SellerReviewsRepository(ref.watch(apiClientProvider)),
);
