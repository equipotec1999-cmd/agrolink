import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/application/auth_controller.dart';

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

/// PIN que la persona invitada muestra en su pantalla para que el dueño la agregue.
class InviteCode {
  const InviteCode({required this.code, required this.email, required this.expiresAt});
  final String code;
  final String email;
  final DateTime expiresAt;
}

/// Invitación que el dueño mandó y la persona todavía no completa.
class PendingInvite {
  const PendingInvite({required this.id, required this.name, required this.email, required this.accepted});
  final String id;
  final String name;
  final String email;

  /// Ya aceptó: tiene un PIN en su pantalla para dictártelo.
  final bool accepted;

  factory PendingInvite.fromJson(Map<String, dynamic> j) => PendingInvite(
        id: '${j['id']}',
        name: j['name'] as String? ?? '',
        email: j['email'] as String? ?? '',
        accepted: j['accepted'] == true,
      );
}

class TeamData {
  const TeamData({required this.members, required this.invitations});
  final List<TeamMember> members;
  final List<PendingInvite> invitations;
}

/// ¿El dueño me invitó a moderación?
class MyInvitation {
  const MyInvitation({required this.invited, required this.accepted});
  final bool invited;
  final bool accepted;
}

class TeamRepository {
  TeamRepository(this._client);
  final ApiClient _client;

  Future<TeamData> moderators() async {
    final r = await _client.get('/team/moderators') as Map<String, dynamic>;
    return TeamData(
      members: [for (final m in r['data'] as List<dynamic>) TeamMember.fromJson(m as Map<String, dynamic>)],
      invitations: [
        for (final i in (r['invitations'] as List<dynamic>? ?? const [])) PendingInvite.fromJson(i as Map<String, dynamic>),
      ],
    );
  }

  /// El dueño invita por correo: a esa persona le sale el aviso para aceptar.
  Future<String> invite(String email) async {
    final r = await _client.post('/team/moderators/invite', body: {'email': email.trim()}) as Map<String, dynamic>;
    return r['message'] as String? ?? 'Invitación enviada';
  }

  /// El dueño escribe el PIN que le dictó la persona.
  Future<void> add(String email, String code) async =>
      _client.post('/team/moderators', body: {'email': email.trim(), 'code': code.trim()});

  Future<void> remove(String userId) async => _client.delete('/team/moderators/$userId');

  Future<MyInvitation> myInvitation() async {
    final r = await _client.get('/me/moderator-invitation') as Map<String, dynamic>;
    final d = r['data'] as Map<String, dynamic>? ?? const {};
    return MyInvitation(invited: d['invited'] == true, accepted: d['accepted'] == true);
  }

  /// Acepta la invitación y regresa el PIN para dictárselo al dueño.
  Future<InviteCode> acceptInvitation() async {
    final r = await _client.post('/me/moderator-invitation/accept') as Map<String, dynamic>;
    return InviteCode(
      code: '${r['code']}',
      email: r['email'] as String? ?? '',
      expiresAt: DateTime.now().add(Duration(minutes: (r['expires_in_minutes'] as num?)?.toInt() ?? 10)),
    );
  }

  Future<void> declineInvitation() async => _client.delete('/me/moderator-invitation');
}

final teamRepositoryProvider = Provider<TeamRepository>((ref) => TeamRepository(ref.watch(apiClientProvider)));

final moderatorsProvider = FutureProvider.autoDispose<TeamData>(
  (ref) => ref.watch(teamRepositoryProvider).moderators(),
);

/// Invitación a moderación de la cuenta actual (para el aviso y el acceso en Configuración).
final myModeratorInvitationProvider = FutureProvider<MyInvitation>((ref) async {
  // Otra cuenta, o ya es moderador: se vuelve a preguntar.
  final user = ref.watch(authProvider);
  if (user == null || user.canModerate) return const MyInvitation(invited: false, accepted: false);
  try {
    return await ref.watch(teamRepositoryProvider).myInvitation();
  } catch (_) {
    return const MyInvitation(invited: false, accepted: false);
  }
});
