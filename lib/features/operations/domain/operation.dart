enum OperationRole { buyer, seller }

/// Estados de la operación (los mismos que el backend). El pago es manual:
/// el comprador avisa que pagó y el vendedor lo confirma.
enum OperationStatus {
  offerAccepted,
  pendingPayment,
  paid,
  preparingDelivery,
  inTransit,
  delivered,
  confirmed,
  completed,
  cancelled,
  dispute;

  /// Valor que entiende el API.
  String get wire => switch (this) {
        offerAccepted => 'oferta_aceptada',
        pendingPayment => 'pendiente_pago',
        paid => 'pagado',
        preparingDelivery => 'preparando_entrega',
        inTransit => 'en_transito',
        delivered => 'entregado',
        confirmed => 'confirmado',
        completed => 'completado',
        cancelled => 'cancelado',
        dispute => 'disputa',
      };

  static OperationStatus fromWire(String v) => switch (v) {
        'pendiente_pago' => pendingPayment,
        'pagado' => paid,
        'preparando_entrega' => preparingDelivery,
        'en_transito' => inTransit,
        'entregado' => delivered,
        'confirmado' => confirmed,
        'completado' => completed,
        'cancelado' => cancelled,
        'disputa' => dispute,
        _ => offerAccepted,
      };

  String get label => switch (this) {
        offerAccepted => 'Oferta aceptada',
        pendingPayment => 'Pendiente de pago',
        paid => 'Pagado',
        preparingDelivery => 'Preparando entrega',
        inTransit => 'En tránsito',
        delivered => 'Entregado',
        confirmed => 'Confirmado',
        completed => 'Completado',
        cancelled => 'Cancelado',
        dispute => 'En disputa',
      };
}

/// Paso de la línea de tiempo de una operación.
class OperationEvent {
  const OperationEvent({required this.status, required this.at, this.note});
  final OperationStatus status;
  final DateTime at;
  final String? note;
}

/// Motivos para abrir una disputa (valor del API => texto).
const disputeReasons = <String, String>{
  'no_llego': 'El pedido no llegó',
  'producto_distinto': 'No es lo que se acordó',
  'cantidad_incompleta': 'Llegó incompleto',
  'producto_danado': 'Llegó en mal estado',
  'pago_no_recibido': 'No recibí el pago',
  'otro': 'Otro problema',
};

/// Disputa de una operación: la abre una parte, la otra da su versión y moderación decide.
class Dispute {
  const Dispute({
    required this.id,
    required this.open,
    required this.reasonLabel,
    required this.description,
    required this.openedByMe,
    required this.canReply,
    required this.createdAt,
    this.response,
    this.decision,
    this.resolutionNote,
  });

  final String id;
  final bool open;
  final String reasonLabel;
  final String description;
  final String? response;
  final bool openedByMe;
  final bool canReply;

  /// favor_comprador | favor_vendedor | reanudar
  final String? decision;
  final String? resolutionNote;
  final DateTime createdAt;

  String get decisionLabel => switch (decision) {
        'favor_comprador' => 'A favor del comprador: la operación se canceló',
        'favor_vendedor' => 'A favor del vendedor: la operación se dio por completada',
        'reanudar' => 'Sin cambios: la operación sigue su curso',
        _ => 'En revisión',
      };
}

class Operation {
  const Operation({
    required this.id,
    required this.status,
    required this.role,
    required this.total,
    required this.quantity,
    required this.unitPrice,
    required this.conversationId,
    required this.listingId,
    required this.listingTitle,
    required this.unit,
    required this.counterpart,
    required this.createdAt,
    this.coverUrl,
    this.actions = const [],
    this.canReview = false,
    this.reviewed = false,
    this.counterpartId = '',
    this.events = const [],
    this.deliveryPin,
    this.canDeliver = false,
    this.pinLocked = false,
    this.canCancel = false,
    this.cancelReason,
    this.canDispute = false,
    this.dispute,
  });

  final String id;
  final OperationStatus status;
  final OperationRole role;
  final double total;
  final double quantity;
  final double unitPrice;
  final String conversationId;
  final String listingId;
  final String listingTitle;
  final String unit;
  final String counterpart;
  final String? coverUrl;
  final DateTime createdAt;

  /// Estados a los que yo puedo pasarla ahora (los calcula el servidor).
  final List<OperationStatus> actions;
  final bool canReview;
  final bool reviewed;
  final String counterpartId;
  final List<OperationEvent> events;

  /// PIN de entrega (solo lo recibe el comprador mientras la operación está activa).
  final String? deliveryPin;

  /// El vendedor puede cerrar la entrega escribiendo el PIN del comprador.
  final bool canDeliver;

  /// Demasiados intentos fallidos: el comprador debe generar otro PIN.
  final bool pinLocked;
  final bool canCancel;
  final String? cancelReason;

  /// Se puede abrir una disputa (activa, o hasta 7 días después de completada, una sola vez).
  final bool canDispute;
  final Dispute? dispute;

  /// Con disputa abierta la operación está congelada hasta que decida moderación.
  bool get frozen => dispute?.open ?? false;
}
