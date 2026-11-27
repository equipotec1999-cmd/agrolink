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
        _ => 'bell',
      };

  /// A dónde lleva al tocarla (hoy todas las notificaciones son de una conversación).
  String? get route => type.startsWith('verification_')
      ? '/verification'
      : (operationId != null && (type == 'operation_updated' || type == 'review_received' || type.startsWith('dispute_'))
          ? '/operations/$operationId'
          : (conversationId == null ? null : '/chat/$conversationId'));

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
