import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Resultado de buscar perfiles (GET /users/search?q=).
class UserSearchResult {
  const UserSearchResult({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.state,
    this.municipality,
    this.verified = false,
    this.featured = false,
    this.listingsCount = 0,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final String? state;
  final String? municipality;
  final bool verified;
  final bool featured;
  final int listingsCount;

  String get place => [municipality, state].where((p) => p != null && p.trim().isNotEmpty).join(', ');

  String get initials {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  factory UserSearchResult.fromJson(Map<String, dynamic> j) {
    String? text(Object? v) => (v is String && v.trim().isNotEmpty) ? v.trim() : null;
    return UserSearchResult(
      id: '${j['id']}',
      name: text(j['name']) ?? 'Usuario',
      avatarUrl: text(j['avatar_url']),
      state: text(j['state']),
      municipality: text(j['municipality']),
      verified: j['is_verified'] == true,
      featured: j['is_featured'] == true,
      listingsCount: int.tryParse('${j['listings_count']}') ?? 0,
    );
  }
}

class UserSearchRepository {
  UserSearchRepository(this._client);
  final ApiClient _client;

  Future<List<UserSearchResult>> search(String query) async {
    final json = await _client.get('/users/search', query: {if (query.trim().isNotEmpty) 'q': query.trim()})
        as Map<String, dynamic>;
    return (json['data'] as List).map((e) => UserSearchResult.fromJson(e as Map<String, dynamic>)).toList();
  }
}

final userSearchRepositoryProvider = Provider<UserSearchRepository>(
  (ref) => UserSearchRepository(ref.watch(apiClientProvider)),
);

final userSearchProvider = FutureProvider.autoDispose.family<List<UserSearchResult>, String>((ref, query) async {
  // Debounce: al escribir, la consulta de cada letra se descarta si llega otra antes de 350 ms.
  if (query.isNotEmpty) {
    var cancelled = false;
    ref.onDispose(() => cancelled = true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (cancelled) return const <UserSearchResult>[];
  }
  return ref.watch(userSearchRepositoryProvider).search(query);
});
