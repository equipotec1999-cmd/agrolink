class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.conversationId,
    this.operationId,
    this.read = false,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? conversationId;
  final String? operationId;
  final bool read;

  /// Símbolo de la marca para el tipo de notificación (clave de CategoryGlyph).
  String get emoji => switch (type) {
        'new_message' => 'chat',
        'offer_received' || 'offer_countered' => 'offer',
        'offer_accepted' => 'deal',
        'operation_updated' => 'package',
        'review_received' => 'star',
        'offer_rejected' || 'offer_cancelled' => 'rejected',
        'listing_rejected' || 'listing_suspended' => 'shield',
        'account_warning' => 'warning',
        'account_suspended' || 'account_deleted' => 'banned',
        'report_resolved' => 'shield',
        'dispute_opened' || 'dispute_replied' => 'flag',
        'dispute_resolved' => 'shield',
        'verification_approved' => 'done',
        'verification_rejected' => 'shield',
        'moderator_invited' => 'shield',
        'mod_report' || 'mod_dispute' => 'flag',
        'mod_listing_review' || 'mod_verification' || 'mod_featured' => 'warning',
        _ => 'bell',
      };

  /// A dónde lleva al tocarla.
  String? get route => notificationRoute(type, conversationId: conversationId, operationId: operationId);

  /// Aviso urgente para el equipo de moderación.
  bool get isModeration => type.startsWith('mod_');

  AppNotification asRead() => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        createdAt: createdAt,
        conversationId: conversationId,
        operationId: operationId,
        read: true,
      );
}

/// Ruta a la que lleva una notificación (también la usan los push).
String? notificationRoute(String type, {String? conversationId, String? operationId}) {
  if (type == 'moderator_invited') return '/team/join';
  if (type.startsWith('mod_')) return '/moderation';
  if (type.startsWith('verification_')) return '/verification';
  final isOp = type == 'operation_updated' || type == 'review_received' || type.startsWith('dispute_');
  if (isOp && operationId != null && operationId.isNotEmpty) return '/operations/$operationId';
  return (conversationId == null || conversationId.isEmpty) ? null : '/chat/$conversationId';
}

