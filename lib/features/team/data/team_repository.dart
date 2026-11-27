import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Integrante del equipo de moderación.
class TeamMember {
  const TeamMember({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
    required this.twoFactorEnabled,
    required this.isOwner,
  });

  final String id;
  final String name;
  final String email;
  final List<String> roles;
  final bool twoFactorEnabled;
  final bool isOwner;

  String get roleLabel => isOwner
      ? 'Dueño de AgroLink'
      : roles.contains('administrador')
          ? 'Administrador'
          : 'Moderador';

  factory TeamMember.fromJson(Map<String, dynamic> j) => TeamMember(
        id: '${j['id']}',
        name: j['name'] as String? ?? '',
        email: j['email'] as String? ?? '',
        roles: [for (final r in (j['roles'] as List<dynamic>? ?? const [])) '$r'],
        twoFactorEnabled: j['two_factor_enabled'] == true,
        isOwner: j['is_owner'] == true,
      );
}

/// Código que una persona muestra en su pantalla para que la agreguen como moderadora.
class InviteCode {
  const InviteCode({required this.code, required this.email, required this.expiresAt});
  final String code;
  final String email;
  final DateTime expiresAt;
}

class TeamRepository {
  TeamRepository(this._client);
  final ApiClient _client;

  Future<List<TeamMember>> moderators() async {
    final r = await _client.get('/team/moderators') as Map<String, dynamic>;
    return [for (final m in r['data'] as List<dynamic>) TeamMember.fromJson(m as Map<String, dynamic>)];
  }

  Future<void> add(String email, String code) async =>
      _client.post('/team/moderators', body: {'email': email.trim(), 'code': code.trim()});

  Future<void> remove(String userId) async => _client.delete('/team/moderators/$userId');

  Future<InviteCode> inviteCode() async {
    final r = await _client.post('/me/moderator-invite-code') as Map<String, dynamic>;
    return InviteCode(
      code: '${r['code']}',
      email: r['email'] as String? ?? '',
      expiresAt: DateTime.now().add(Duration(minutes: (r['expires_in_minutes'] as num?)?.toInt() ?? 10)),
    );
  }
}

final teamRepositoryProvider = Provider<TeamRepository>((ref) => TeamRepository(ref.watch(apiClientProvider)));

final moderatorsProvider = FutureProvider.autoDispose<List<TeamMember>>(
  (ref) => ref.watch(teamRepositoryProvider).moderators(),
);
