import 'dart:io';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/token_storage.dart';
import '../application/auth_controller.dart';
import 'auth_repository.dart';

/// Implementación real contra Laravel + Sanctum (POST /api/login, /api/register,
/// /api/logout, GET /api/me). Guarda el token en TokenStorage (cifrado) al iniciar
/// sesión y lo borra al cerrarla.
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._client, this._tokenStorage);

  final ApiClient _client;
  final TokenStorage _tokenStorage;

  @override
  Future<AppUser> login(String email, String password) async {
    final json = await _client.post(
      '/login',
      withAuth: false,
      body: {
        'email': email,
        'password': password,
        // Sanctum nombra el token con esto (útil para "cerrar sesión en otros dispositivos"
        // más adelante); no es un identificador de seguridad por sí solo.
        'device_name': 'agrolink-android',
      },
    );
    if (json['requires_two_factor'] == true) {
      throw TwoFactorRequired(json['challenge_token'] as String);
    }
    // La cuenta aún no confirma su correo: el servidor ya mandó un código nuevo.
    if (json['requires_verification'] == true) {
      final v = (json['verification'] as Map<String, dynamic>?) ?? const {};
      throw ContactVerificationRequired(
        channel: 'email',
        destination: v['destination'] as String? ?? email.trim().toLowerCase(),
      );
    }
    await _tokenStorage.save(json['token'] as String);
    return _userFromJson(json['user'] as Map<String, dynamic>);
  }

  @override
  Future<AppUser> completeTwoFactor(String challengeToken, {String? code, String? recoveryCode}) async {
    final json = await _client.post(
      '/two-factor/challenge',
      bearer: challengeToken,
      body: {
        if (code != null) 'code': code,
        if (recoveryCode != null) 'recovery_code': recoveryCode,
      },
    );
    await _tokenStorage.save(json['token'] as String);
    return _userFromJson(json['user'] as Map<String, dynamic>);
  }

  @override
  Future<AppUser> register(String name, String email, String password, UserIntent intent,
      {String? phone, String? lastname}) async {
    final json = await _client.post(
      '/register',
      withAuth: false,
      body: {
        'name': name,
        if (lastname != null && lastname.trim().isNotEmpty) 'lastname': lastname.trim(),
        'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'password_confirmation': password,
        'accept_terms': true,
      },
    );
    // Confirmación apagada: el servidor ya entrega el token y la cuenta entra directo.
    final token = json['token'] as String?;
    if (token != null) {
      await _tokenStorage.save(token);
      return _userFromJson(json['user'] as Map<String, dynamic>, intent: intent);
    }
    // Confirmación encendida: hay que validar el código enviado al correo.
    final v = (json['verification'] as Map<String, dynamic>?) ?? const {};
    throw ContactVerificationRequired(
      channel: 'email',
      destination: v['destination'] as String? ?? email.trim(),
    );
  }

  @override
  Future<AppUser> verifyContact({required String destination, required String code}) async {
    final json = await _client.post(
      '/verify-contact',
      withAuth: false,
      body: {'destination': destination, 'code': code, 'device_name': 'app'},
    );
    await _tokenStorage.save(json['token'] as String);
    return _userFromJson(json['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> resendVerification(String destination) async {
    await _client.post('/resend-verification', withAuth: false, body: {'destination': destination});
  }

  @override
  Future<void> forgotPassword(String email) async {
    await _client.post('/forgot-password', withAuth: false, body: {'email': email});
  }

  @override
  Future<void> resetPassword(String email, String code, String password) async {
    await _client.post('/reset-password', withAuth: false, body: {'email': email, 'code': code, 'password': password});
  }

  @override
  Future<void> logout() async {
    try {
      await _client.post('/logout');
    } on ApiException {
      // Si el token ya no era válido, no importa: igual lo borramos localmente.
    } on SocketException {
      // Sin conexión: cerramos sesión localmente de todos modos.
    }
    await _tokenStorage.clear();
  }

  @override
  Future<AppUser?> restoreSession() async {
    final token = await _tokenStorage.read();
    if (token == null) return null;

    try {
      final response = await _client.get('/me') as Map<String, dynamic>;
      // A diferencia de /login y /register (donde el UserResource va embebido
      // en un array manual y por eso NO se envuelve), aquí el controller regresa
      // el Resource directo como respuesta raíz, así que Laravel SÍ lo envuelve
      // en {"data": {...}} por el comportamiento default de JsonResource.
      final json = response['data'] as Map<String, dynamic>;
      return _userFromJson(json);
    } catch (_) {
      // Token vencido/revocado o sin conexión al abrir la app: mejor pedir login de nuevo
      // que dejar a alguien "atorado" en un estado de sesión que ya no sirve.
      await _tokenStorage.clear();
      return null;
    }
  }

  AppUser _userFromJson(Map<String, dynamic> json, {UserIntent intent = UserIntent.both}) {
    final profile = (json['profile'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return AppUser(
      id: json['id'] as int,
      name: json['name'] as String,
      lastname: json['lastname'] as String?,
      email: json['email'] as String,
      phone: json['phone'] as String?,
      emailVerified: json['email_verified'] == true,
      sellerVerified: json['seller_verified'] == true,
      canReviewDocuments: json['can_review_documents'] == true,
      isOwner: json['is_owner'] == true,
      intent: intent,
      canModerate: json['can_moderate'] == true,
      twoFactorEnabled: json['two_factor_enabled'] == true,
      twoFactorRequired: json['two_factor_required'] == true,
      canManageRules: json['can_manage_rules'] == true,
      bio: profile['bio'] as String?,
      state: profile['state'] as String?,
      municipality: profile['municipality'] as String?,
      avatarUrl: profile['avatar_url'] as String?,
      mustAcceptTerms: json['must_accept_terms'] == true,
      termsCurrentVersion: json['terms_current_version'] as String?,
    );
  }
}
