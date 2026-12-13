import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Precio de destacar: 20 MXN el primer día y un peso menos cada día extra, mínimo 8 por día.
/// (La API calcula lo mismo; aquí solo se usa para mostrar el desglose al instante.)
abstract final class FeaturedPricing {
  static const firstDay = 20;
  static const minDay = 8;
  static const maxDays = 60;

  static int dayPrice(int n) => (firstDay - (n - 1)) < minDay ? minDay : firstDay - (n - 1);

  static int total(int days) {
    var sum = 0;
    for (var n = 1; n <= days.clamp(1, maxDays); n++) {
      sum += dayPrice(n);
    }
    return sum;
  }

  /// Lo que se ahorra frente a pagar el precio del primer día todos los días.
  static int savings(int days) => firstDay * days.clamp(1, maxDays) - total(days);
}

/// Solicitud de destacado pagado (la ve el usuario y moderación).
class FeaturedRequestItem {
  const FeaturedRequestItem({
    required this.id,
    required this.isProfile,
    required this.days,
    required this.amount,
    required this.status,
    this.listingId,
    this.listingTitle,
    this.userId,
    this.userName,
    this.note,
    this.createdAt,
    this.paid = false,
  });

  final String id;
  final bool isProfile;
  final int days;
  final double amount;
  final String status; // pendiente_pago | activa | rechazada | cancelada
  final String? listingId;
  final String? listingTitle;
  final String? userId;
  final String? userName;
  final String? note;
  final DateTime? createdAt;

  /// Ya se pagó en la app: moderación solo tiene que activarlo.
  final bool paid;

  factory FeaturedRequestItem.fromJson(Map<String, dynamic> j) => FeaturedRequestItem(
        id: '${j['id']}',
        isProfile: j['type'] == 'profile',
        days: int.tryParse('${j['days']}') ?? 1,
        amount: double.tryParse('${j['amount']}') ?? 0,
        status: '${j['status'] ?? ''}',
        listingId: j['listing_id'] == null ? null : '${j['listing_id']}',
        listingTitle: j['listing_title'] as String?,
        userId: j['user_id'] == null ? null : '${j['user_id']}',
        userName: j['user_name'] as String?,
        note: j['note'] as String?,
        createdAt: DateTime.tryParse('${j['created_at']}'),
        paid: j['paid'] == true,
      );
}

class FeaturedRepository {
  FeaturedRepository(this._client);
  final ApiClient _client;

  /// ¿Ya está abierta la venta de destacados a los usuarios? (FEATURED_SALES_ENABLED en la API)
  Future<bool> salesEnabled() async {
    final json = await _client.get('/featured/pricing', query: {'days': '1'}) as Map<String, dynamic>;
    return (json['data'] as Map<String, dynamic>)['enabled'] == true;
  }

  /// Pide destacar una publicación propia o el perfil. Devuelve las instrucciones de pago.
  Future<String> request({required int days, String? listingId}) async {
    final json = await _client.post('/featured/requests', body: {
      'type': listingId == null ? 'profile' : 'listing',
      if (listingId != null) 'listing_id': int.tryParse(listingId) ?? listingId,
      'days': days,
    }) as Map<String, dynamic>;
    return '${(json['data'] as Map<String, dynamic>)['payment_instructions'] ?? ''}';
  }

  /// Pide el destacado y lo paga en la app de una vez. Devuelve la solicitud ya pagada.
  Future<FeaturedRequestItem> requestAndPay({
    required int days,
    String? listingId,
    String method = 'spei',
  }) async {
    final created = await _client.post('/featured/requests', body: {
      'type': listingId == null ? 'profile' : 'listing',
      if (listingId != null) 'listing_id': int.tryParse(listingId) ?? listingId,
      'days': days,
    }) as Map<String, dynamic>;
    final id = '${(created['data'] as Map<String, dynamic>)['id']}';

    final paid = await _client.post('/featured/requests/$id/pay', body: {'method': method}) as Map<String, dynamic>;
    final data = paid['data'] as Map<String, dynamic>;
    return FeaturedRequestItem.fromJson(data['featured_request'] as Map<String, dynamic>);
  }

  /// Mis solicitudes de destacado (pagadas y pendientes).
  Future<List<FeaturedRequestItem>> myRequests() async {
    final json = await _client.get('/my/featured-requests') as Map<String, dynamic>;
    return (json['data'] as List).map((e) => FeaturedRequestItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  // ---- Moderación ----
  Future<void> featureListing(String listingId, int days) =>
      _client.post('/moderation/listings/$listingId/feature', body: {'days': days});
  Future<void> unfeatureListing(String listingId) => _client.delete('/moderation/listings/$listingId/feature');
  Future<void> featureUser(String userId, int days) => _client.post('/moderation/users/$userId/feature', body: {'days': days});
  Future<void> unfeatureUser(String userId) => _client.delete('/moderation/users/$userId/feature');

  Future<List<FeaturedRequestItem>> pendingRequests() async {
    final json = await _client.get('/moderation/featured-requests') as Map<String, dynamic>;
    return (json['data'] as List).map((e) => FeaturedRequestItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> activate(String id) => _client.post('/moderation/featured-requests/$id/activate');
  Future<void> reject(String id, String reason) =>
      _client.post('/moderation/featured-requests/$id/reject', body: {'reason': reason});
}

final featuredRepositoryProvider = Provider<FeaturedRepository>(
  (ref) => FeaturedRepository(ref.watch(apiClientProvider)),
);

/// La opción de pagar un destacado solo aparece cuando la API la habilita.
final featuredSalesEnabledProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.watch(featuredRepositoryProvider).salesEnabled();
  } catch (_) {
    return false;
  }
});

final featuredRequestsProvider = FutureProvider.autoDispose<List<FeaturedRequestItem>>(
  (ref) => ref.watch(featuredRepositoryProvider).pendingRequests(),
);
