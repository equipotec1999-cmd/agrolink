import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Perfil público de un usuario (GET /users/{id}/public): lo que cualquiera puede ver.
class PublicProfile {
  const PublicProfile({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.bio,
    this.state,
    this.municipality,
    this.verified = false,
    this.featured = false,
    this.memberSince,
    this.completedOps = 0,
    this.reviewsCount = 0,
    this.average = 0,
    this.listingsCount = 0,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String? bio;
  final String? state;
  final String? municipality;
  final bool verified;
  final bool featured;
  final int? memberSince;
  final int completedOps;
  final int reviewsCount;
  final double average;
  final int listingsCount;

  String get place => [municipality, state].where((p) => p != null && p.trim().isNotEmpty).join(', ');

  String get initials {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  factory PublicProfile.fromJson(Map<String, dynamic> j) {
    int toInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    double toDouble(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    String? text(Object? v) => (v is String && v.trim().isNotEmpty) ? v.trim() : null;
    return PublicProfile(
      id: '${j['id']}',
      name: text(j['name']) ?? 'Usuario',
      avatarUrl: text(j['avatar_url']),
      bio: text(j['bio']),
      state: text(j['state']),
      municipality: text(j['municipality']),
      verified: j['is_verified'] == true,
      featured: j['is_featured'] == true,
      memberSince: j['member_since'] == null ? null : toInt(j['member_since']),
      completedOps: toInt(j['completed_operations']),
      reviewsCount: toInt(j['reviews_count']),
      average: toDouble(j['average']),
      listingsCount: toInt(j['listings_count']),
    );
  }
}

class PublicProfileRepository {
  PublicProfileRepository(this._client);
  final ApiClient _client;

  Future<PublicProfile> byId(String userId) async {
    final json = await _client.get('/users/$userId/public') as Map<String, dynamic>;
    return PublicProfile.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final publicProfileRepositoryProvider = Provider<PublicProfileRepository>(
  (ref) => PublicProfileRepository(ref.watch(apiClientProvider)),
);

final publicProfileProvider = FutureProvider.autoDispose.family<PublicProfile, String>(
  (ref, userId) => ref.watch(publicProfileRepositoryProvider).byId(userId),
);
