import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Motivos de reporte: el valor es el que guarda el backend; la etiqueta, lo que ve la persona.
const reportReasons = <String, String>{
  'fraude': 'Fraude',
  'informacion_falsa': 'Información falsa',
  'producto_inexistente': 'Producto inexistente',
  'documentacion_sospechosa': 'Documentación sospechosa',
  'publicacion_duplicada': 'Publicación duplicada',
  'conducta_inapropiada': 'Conducta inapropiada',
  'producto_no_permitido': 'Producto no permitido',
  'otro': 'Otro',
};

/// Publicación visible en espera de revisión.
class QueueItem {
  const QueueItem({
    required this.id,
    required this.title,
    required this.price,
    required this.seller,
    required this.place,
    required this.openReports,
    this.coverUrl,
    this.pendingDocuments = 0,
  });

  final String id;
  final String title;
  final double price;
  final String seller;
  final String place;
  final int openReports;
  final String? coverUrl;

  /// Documentos que subió el vendedor y aún no se revisan (se verifican al aprobar).
  final int pendingDocuments;
}

class ReportItem {
  const ReportItem({
    required this.id,
    required this.reason,
    required this.reporter,
    required this.listingId,
    required this.listingTitle,
    required this.listingStatus,
    required this.seller,
    this.description,
    this.userId,
    this.userName,
    this.account,
  });

  final String id;
  final String? userId; // si el reporte es de un usuario (no de una publicación)
  final String? userName;
  bool get isUserReport => userId != null;
  final String reason; // valor del backend
  final String? description;
  final String reporter;
  final String? listingId;
  final String listingTitle;
  final String listingStatus;
  final String seller;

  /// Cuenta sobre la que caería una advertencia, sanción o eliminación (reportada o dueña de la publicación).
  final ReportedAccount? account;

  String get reasonLabel => reportReasons[reason] ?? reason;
}

class ReportedAccount {
  const ReportedAccount({required this.id, required this.name, this.warnings = 0, this.suspendedUntil, this.deleted = false});
  final String id;
  final String name;
  final int warnings;
  final DateTime? suspendedUntil;
  final bool deleted;
}

enum ReportAction {
  dismiss('descartar'),
  resolve('resolve'),
  hideListing('ocultar_publicacion'),
  warn('advertir'),
  suspend('sancionar'),
  deleteAccount('eliminar_cuenta');

  const ReportAction(this.wire);
  final String wire;
}

abstract interface class ModerationRepository {
  /// Cualquier usuario con sesión: reportar una publicación.
  Future<void> reportListing(String listingId, String reason, {String? description});

  /// Cualquier usuario con sesión: reportar a otro usuario (p. ej. un vendedor).
  Future<void> reportUser(String userId, String reason, {String? description});

  Future<List<QueueItem>> queue();
  Future<void> approve(String listingId);
  Future<void> reject(String listingId, String reason);
  Future<void> suspendListing(String listingId, String reason);
  Future<void> deleteListing(String listingId, String reason);

  Future<List<ReportItem>> reports();
  /// [days] solo para [ReportAction.suspend] (1, 3, 7, 15 o 30).
  Future<void> resolveReport(String reportId, ReportAction action, {String? note, int? days});
}

final moderationRepositoryProvider = Provider<ModerationRepository>(
  (ref) => throw UnimplementedError('moderationRepositoryProvider debe sobreescribirse en main.dart'),
);

final moderationQueueProvider = FutureProvider.autoDispose<List<QueueItem>>(
  (ref) => ref.watch(moderationRepositoryProvider).queue(),
);

final moderationReportsProvider = FutureProvider.autoDispose<List<ReportItem>>(
  (ref) => ref.watch(moderationRepositoryProvider).reports(),
);

class ApiModerationRepository implements ModerationRepository {
  ApiModerationRepository(this._client);

  final ApiClient _client;

  @override
  Future<void> reportListing(String listingId, String reason, {String? description}) async {
    await _client.post('/listings/$listingId/report', body: {
      'reason': reason,
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
    });
  }

  @override
  Future<void> reportUser(String userId, String reason, {String? description}) async {
    await _client.post('/users/$userId/report', body: {
      'reason': reason,
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
    });
  }

  @override
  Future<List<QueueItem>> queue() async {
    final response = await _client.get('/moderation/listings') as Map<String, dynamic>;
    return (response['data'] as List<dynamic>).map((raw) {
      final json = raw as Map<String, dynamic>;
      final seller = json['seller'] as Map<String, dynamic>? ?? const {};
      final loc = json['location'] as Map<String, dynamic>?;
      final media = json['media'] as List<dynamic>? ?? const [];
      final place = [loc?['municipality'], loc?['state']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
      return QueueItem(
        id: '${json['id']}',
        title: json['title'] as String? ?? '',
        price: double.tryParse('${json['price'] ?? 0}') ?? 0,
        seller: seller['name'] as String? ?? '',
        place: place,
        openReports: int.tryParse('${json['open_reports']}') ?? 0,
        coverUrl: media.isEmpty ? null : (media.first as Map<String, dynamic>)['url'] as String?,
        pendingDocuments: (json['documents'] as List<dynamic>? ?? const [])
            .where((d) => (d as Map<String, dynamic>)['status'] == 'pendiente')
            .length,
      );
    }).toList();
  }

  @override
  Future<void> approve(String listingId) async {
    await _client.post('/moderation/listings/$listingId/approve');
  }

  @override
  Future<void> reject(String listingId, String reason) async {
    await _client.post('/moderation/listings/$listingId/reject', body: {'reason': reason});
  }

  @override
  Future<void> suspendListing(String listingId, String reason) async {
    await _client.post('/moderation/listings/$listingId/suspend', body: {'reason': reason});
  }

  @override
  Future<void> deleteListing(String listingId, String reason) async {
    await _client.delete('/moderation/listings/$listingId', body: {'reason': reason});
  }

  @override
  Future<List<ReportItem>> reports() async {
    final response = await _client.get('/moderation/reports') as Map<String, dynamic>;
    return (response['data'] as List<dynamic>).map((raw) {
      final json = raw as Map<String, dynamic>;
      final listing = json['listing'] as Map<String, dynamic>?;
      final user = json['user'] as Map<String, dynamic>?;
      final acc = json['account'] as Map<String, dynamic>?;
      return ReportItem(
        account: acc == null
            ? null
            : ReportedAccount(
                id: '${acc['id']}',
                name: acc['name'] as String? ?? '',
                warnings: int.tryParse('${acc['warnings']}') ?? 0,
                suspendedUntil: DateTime.tryParse('${acc['suspended_until']}')?.toLocal(),
                deleted: acc['deleted'] == true,
              ),
        userId: user == null ? null : '${user['id']}',
        userName: user?['name'] as String?,
        id: '${json['id']}',
        reason: '${json['reason']}',
        description: json['description'] as String?,
        reporter: json['reporter_name'] as String? ?? '',
        listingId: listing == null ? null : '${listing['id']}',
        listingTitle: listing?['title'] as String? ?? (user != null ? '' : '(publicación eliminada)'),
        listingStatus: listing?['status'] as String? ?? '',
        seller: listing?['seller_name'] as String? ?? '',
      );
    }).toList();
  }

  @override
  Future<void> resolveReport(String reportId, ReportAction action, {String? note, int? days}) async {
    await _client.post('/moderation/reports/$reportId/resolve', body: {
      'action': action.wire,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      if (days != null) 'days': days,
    });
  }
}
