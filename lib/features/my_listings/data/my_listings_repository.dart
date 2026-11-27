import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../listings/domain/listing_draft.dart' show DraftDocument;

import '../../../core/network/api_client.dart';
import '../../auth/application/auth_controller.dart';

/// Documento ya subido a una publicación propia.
class MyListingDoc {
  const MyListingDoc({required this.id, required this.name, required this.status, this.url});
  final String id;
  final String name;
  final String status; // pendiente, verified, rechazada, vencida, not_applicable
  final String? url;

  String get statusLabel => switch (status) {
        'verified' => 'Verificado',
        'rechazada' => 'Rechazado',
        'vencida' => 'Vencido',
        'not_applicable' => 'No aplica',
        _ => 'Pendiente',
      };

  factory MyListingDoc.fromJson(Map<String, dynamic> j) => MyListingDoc(
        id: '${j['id']}',
        name: j['name'] as String? ?? 'Documento',
        status: j['status'] as String? ?? 'pendiente',
        url: j['url'] as String?,
      );
}

/// Foto de una publicación propia (la primera es la portada).
class MyListingPhoto {
  const MyListingPhoto({required this.id, required this.url});
  final String id;
  final String url;

  factory MyListingPhoto.fromJson(Map<String, dynamic> j) => MyListingPhoto(id: '${j['id']}', url: j['url'] as String? ?? '');
}

/// Una publicación propia, con lo necesario para gestionarla (estado, motivo de moderación…).
class MyListing {
  const MyListing({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.quantity,
    required this.unit,
    required this.negotiable,
    required this.status,
    this.moderationNote,
    this.coverUrl,
    this.documents = const [],
    this.photos = const [],
    this.draftExpiresAt,
  });

  final String id;
  final String title;
  final String description;
  final double price;
  final double quantity;
  final String unit;
  final bool negotiable;

  /// Valor del backend: draft, pending_review, published, rejected, suspended, sold, expired, archived.
  final String status;
  final String? moderationNote;
  final String? coverUrl;
  final List<MyListingDoc> documents;
  final List<MyListingPhoto> photos;

  /// Solo borradores: cuándo se borra solo (7 días después de creado).
  final DateTime? draftExpiresAt;

  /// Días que le quedan al borrador (mínimo 0).
  int? get draftDaysLeft {
    final at = draftExpiresAt;
    if (at == null) return null;
    final m = at.difference(DateTime.now()).inMinutes;
    return m <= 0 ? 0 : (m / (24 * 60)).ceil();
  }

  /// Visible para los compradores. Cualquier otro estado se abre como vista previa.
  bool get isPublic => status == 'publicada';

  bool get canResubmit => status == 'rechazada' || status == 'suspended';

  /// Archivada o vencida: se puede reactivar, pero vuelve a pasar por revisión.
  bool get canReactivate => status == 'archivada' || status == 'vencida';
  bool get canPublish => status == 'borrador';
  bool get canArchive => const {'publicada', 'en_revision', 'rechazada', 'suspended', 'vencida'}.contains(status);

  String get statusLabel => switch (status) {
        'borrador' => 'Borrador',
        'en_revision' => 'En revisión',
        'publicada' => 'Publicado',
        'rechazada' => 'Rechazado',
        'suspended' => 'Suspendido',
        'sold' => 'Vendido',
        'vencida' => 'Vencido',
        'archivada' => 'Archivado',
        _ => status,
      };

  factory MyListing.fromJson(Map<String, dynamic> json) {
    final media = json['media'] as List<dynamic>? ?? const [];
    final note = json['moderation_note'] as String?;
    return MyListing(
      id: '${json['id']}',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      price: double.tryParse('${json['price'] ?? 0}') ?? 0,
      quantity: double.tryParse('${json['quantity'] ?? 1}') ?? 1,
      unit: json['unit'] as String? ?? '',
      negotiable: json['negotiable'] == true,
      status: json['status'] as String? ?? '',
      moderationNote: note == null || note.trim().isEmpty ? null : note.trim(),
      coverUrl: media.isEmpty ? null : (media.first as Map<String, dynamic>)['url'] as String?,
      documents: (json['documents'] as List<dynamic>? ?? const [])
          .map((d) => MyListingDoc.fromJson(d as Map<String, dynamic>))
          .toList(),
      photos: media.map((m) => MyListingPhoto.fromJson(m as Map<String, dynamic>)).toList(),
      draftExpiresAt: DateTime.tryParse(json['draft_expires_at'] as String? ?? '')?.toLocal(),
    );
  }
}

abstract interface class MyListingsRepository {
  Future<List<MyListing>> list();
  Future<void> resubmit(String id);
  Future<void> publish(String id);
  Future<void> archive(String id);
  Future<void> delete(String id);
  /// Guarda los cambios. Devuelve true si la publicación regresó a revisión (cambió título o descripción).
  Future<bool> update(String id, {String? title, String? description, double? price, double? quantity, bool? negotiable});
  Future<MyListingDoc> uploadDocument(String id, DraftDocument doc);
  Future<void> deleteDocument(String id, String docId);

  /// Sube una foto. [sentToReview] = la publicación estaba visible y pasó a revisión.
  Future<({MyListingPhoto photo, bool sentToReview})> uploadPhoto(String id, String path);
  Future<void> deletePhoto(String id, String photoId);
  Future<void> reorderPhotos(String id, List<String> photoIds);
}

final myListingsRepositoryProvider = Provider<MyListingsRepository>(
  (ref) => throw UnimplementedError('myListingsRepositoryProvider debe sobreescribirse en main.dart'),
);

final myListingsProvider = FutureProvider.autoDispose<List<MyListing>>((ref) {
  // Depende de la sesión: al cambiar de usuario se vuelve a pedir (no se ven las del anterior).
  if (ref.watch(authProvider) == null) return const <MyListing>[];
  return ref.watch(myListingsRepositoryProvider).list();
});

class ApiMyListingsRepository implements MyListingsRepository {
  ApiMyListingsRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<MyListing>> list() async {
    final response = await _client.get('/my/listings') as Map<String, dynamic>;
    return (response['data'] as List<dynamic>).map((e) => MyListing.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<void> resubmit(String id) async => _client.post('/listings/$id/resubmit');

  @override
  Future<void> publish(String id) async => _client.post('/listings/$id/publish');

  @override
  Future<void> archive(String id) async => _client.post('/listings/$id/archive');

  @override
  Future<void> delete(String id) async => _client.delete('/listings/$id');

  @override
  Future<bool> update(String id,
      {String? title, String? description, double? price, double? quantity, bool? negotiable}) async {
    final r = await _client.patch('/listings/$id', body: {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (price != null) 'price': price,
      if (quantity != null) 'quantity': quantity,
      if (negotiable != null) 'negotiable': negotiable,
    });
    return r is Map<String, dynamic> && r['sent_to_review'] == true;
  }

  @override
  Future<MyListingDoc> uploadDocument(String id, DraftDocument doc) async {
    final r = await _client.postMultipartBytes('/listings/$id/documents',
        fieldName: 'document', bytes: doc.bytes, filename: doc.name) as Map<String, dynamic>;
    return MyListingDoc.fromJson(r['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> deleteDocument(String id, String docId) async => _client.delete('/listings/$id/documents/$docId');

  @override
  Future<({MyListingPhoto photo, bool sentToReview})> uploadPhoto(String id, String path) async {
    final r = await _client.postMultipart('/listings/$id/media', fieldName: 'foto', filePath: path) as Map<String, dynamic>;
    return (
      photo: MyListingPhoto.fromJson(r['data'] as Map<String, dynamic>),
      sentToReview: r['sent_to_review'] == true,
    );
  }

  @override
  Future<void> deletePhoto(String id, String photoId) async => _client.delete('/listings/$id/media/$photoId');

  @override
  Future<void> reorderPhotos(String id, List<String> photoIds) async =>
      _client.post('/listings/$id/media/order', body: {'ids': photoIds.map(int.parse).toList()});
}
