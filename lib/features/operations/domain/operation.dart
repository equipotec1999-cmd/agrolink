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

/// Formas de pago que acepta la app.
enum PaymentMethod {
  spei,
  card,
  cashOnDelivery;

  String get wire => switch (this) {
        spei => 'spei',
        card => 'tarjeta',
        cashOnDelivery => 'efectivo_entrega',
      };

  static PaymentMethod fromWire(String v) => switch (v) {
        'tarjeta' => card,
        'efectivo_entrega' => cashOnDelivery,
        _ => spei,
      };

  String get label => switch (this) {
        spei => 'Transferencia (SPEI)',
        card => 'Tarjeta',
        cashOnDelivery => 'Efectivo al recibir',
      };

  String get hint => switch (this) {
        spei => 'Desde tu app del banco. AgroLink retiene el dinero hasta la entrega.',
        card => 'Pago con tarjeta. AgroLink retiene el dinero hasta la entrega.',
        cashOnDelivery => 'Le pagas al vendedor en mano. AgroLink no retiene nada.',
      };
}

/// Pago digital de una compra. Con `escrow` el dinero está retenido por AgroLink y se le
/// entrega al vendedor cuando comprador y vendedor confirman la entrega con su código.
class Payment {
  const Payment({
    required this.id,
    required this.productAmount,
    required this.deliveryAmount,
    required this.total,
    required this.commission,
    required this.commissionRate,
    required this.sellerAmount,
    required this.status,
    required this.method,
    required this.escrow,
    this.reference,
    this.heldAt,
    this.releasedAt,
    this.refundedAt,
  });

  final String id;
  final double productAmount;
  final double deliveryAmount;
  final double total;

  /// Comisión de AgroLink (se le descuenta al vendedor, no al comprador).
  final double commission;
  final double commissionRate;
  final double sellerAmount;

  /// retenido | liberado | reembolsado
  final String status;
  final PaymentMethod method;
  final bool escrow;
  final String? reference;
  final DateTime? heldAt;
  final DateTime? releasedAt;
  final DateTime? refundedAt;

  bool get held => status == 'retenido';
  bool get released => status == 'liberado';
  bool get refunded => status == 'reembolsado';

  String get statusLabel => switch (status) {
        'liberado' => 'Pago entregado al vendedor',
        'reembolsado' => 'Pago devuelto al comprador',
        _ => escrow ? 'Pago retenido por AgroLink' : 'Se paga en efectivo al recibir',
      };

  /// La comisión como texto («5%»), sin decimales de más.
  String get commissionLabel {
    final pct = commissionRate * 100;
    return '${pct == pct.roundToDouble() ? pct.toStringAsFixed(0) : pct.toStringAsFixed(1)}%';
  }
}

/// Lo que costaría pagar una operación que todavía no se ha pagado.
class PaymentQuote {
  const PaymentQuote({
    required this.productAmount,
    required this.deliveryAmount,
    required this.total,
    required this.commission,
    required this.commissionRate,
    required this.sellerAmount,
  });

  final double productAmount;
  final double deliveryAmount;
  final double total;
  final double commission;
  final double commissionRate;
  final double sellerAmount;

  String get commissionLabel {
    final pct = commissionRate * 100;
    return '${pct == pct.roundToDouble() ? pct.toStringAsFixed(0) : pct.toStringAsFixed(1)}%';
  }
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
    this.sellerDelivery = false,
    this.deliveryCost = 0,
    this.grandTotal = 0,
    this.payment,
    this.paymentQuote,
    this.canPay = false,
    this.escrow = false,
    this.iConfirmed = false,
    this.otherConfirmed = false,
    this.collectionCode,
    this.canConfirm = false,
    this.collectionCodeLocked = false,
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

  /// El vendedor lleva el pedido: su viaje se cobra aparte del producto.
  final bool sellerDelivery;
  final double deliveryCost;

  /// Producto + viaje: lo que paga el comprador.
  final double grandTotal;

  /// El pago, si ya se hizo.
  final Payment? payment;

  /// Lo que costaría pagar (solo cuando todavía no se ha pagado).
  final PaymentQuote? paymentQuote;

  /// El comprador puede pagar ahora.
  final bool canPay;

  /// Hay dinero retenido: hacen falta los dos códigos para soltarlo.
  final bool escrow;

  /// Yo ya escribí el código del otro.
  final bool iConfirmed;

  /// El otro ya escribió mi código.
  final bool otherConfirmed;

  /// Código de cobro del vendedor (solo lo recibe él; lo dicta al comprador).
  final String? collectionCode;

  /// Me toca escribir el código del otro para liberar el pago.
  final bool canConfirm;

  /// Demasiados intentos: el vendedor debe generar otro código de cobro.
  final bool collectionCodeLocked;

  /// Con disputa abierta la operación está congelada hasta que decida moderación.
  bool get frozen => dispute?.open ?? false;

  /// El total que de verdad se cobra (con el viaje si lo hay).
  double get payable => grandTotal > 0 ? grandTotal : total;
}
