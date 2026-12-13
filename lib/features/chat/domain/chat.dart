enum OfferStatus { sent, accepted, rejected, countered, cancelled, expired }

extension OfferStatusX on OfferStatus {
  String get label => switch (this) {
        OfferStatus.sent => 'Enviada',
        OfferStatus.accepted => 'Aceptada',
        OfferStatus.rejected => 'Rechazada',
        OfferStatus.countered => 'Contraofertada',
        OfferStatus.cancelled => 'Cancelada',
        OfferStatus.expired => 'Expirada',
      };

  bool get isOpen => this == OfferStatus.sent;

  static OfferStatus fromWire(String v) => switch (v) {
        'aceptada' => OfferStatus.accepted,
        'rechazada' => OfferStatus.rejected,
        'contraoferta' => OfferStatus.countered,
        'cancelled' => OfferStatus.cancelled,
        'vencida' => OfferStatus.expired,
        _ => OfferStatus.sent,
      };
}

class Offer {
  const Offer({
    required this.id,
    required this.amount,
    required this.quantity,
    required this.status,
    this.expiresAt,
    this.operationId,
  });

  final String id;
  final double amount; // precio POR UNIDAD (según el tipo de precio de la publicación)
  final double quantity;
  final OfferStatus status;
  final DateTime? expiresAt;

  /// Presente cuando la oferta fue aceptada: la operación que se creó.
  final String? operationId;

  double get total => amount * quantity;

  Offer copyWith({OfferStatus? status, String? operationId}) => Offer(
        id: id,
        amount: amount,
        quantity: quantity,
        status: status ?? this.status,
        expiresAt: expiresAt,
        operationId: operationId ?? this.operationId,
      );
}

/// Ubicación real que alguien compartió en el chat para acordar la entrega.
class ChatLocation {
  const ChatLocation({required this.lat, required this.lng, this.label});

  final double lat;
  final double lng;
  final String? label;

  /// Abre Google Maps (app o navegador) en ese punto.
  Uri get mapsUri => Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');

  /// Indicaciones para llegar desde donde está quien la abre.
  Uri get directionsUri => Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

  String get coords => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

/// Mensaje de una conversación: texto, oferta (`offer`) o ubicación (`location`).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.at,
    this.text = '',
    this.offer,
    this.location,
    this.pending = false,
    this.failed = false,
  });

  /// Id del servidor (numérico, como texto). Los mensajes aún sin confirmar
  /// llevan un id local que empieza con `tmp-`.
  final String id;
  final bool mine;
  final DateTime at;
  final String text;
  final Offer? offer;
  final ChatLocation? location;

  /// Enviado en la UI pero sin respuesta del servidor todavía.
  final bool pending;

  /// El servidor lo rechazó o no hubo red; se puede reintentar.
  final bool failed;

  bool get isLocal => id.startsWith('tmp-');

  ChatMessage copyWith({bool? pending, bool? failed, Offer? offer}) => ChatMessage(
        id: id,
        mine: mine,
        at: at,
        text: text,
        offer: offer ?? this.offer,
        location: location,
        pending: pending ?? this.pending,
        failed: failed ?? this.failed,
      );
}

/// Cada conversación pertenece a UNA publicación (requisito del negocio) y a un
/// par comprador-vendedor. Los mensajes se cargan al abrirla; la bandeja solo
/// trae el resumen (último mensaje y no leídos).
class Conversation {
  const Conversation({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.listingEmoji,
    required this.listingColorKey,
    required this.listingPrice,
    required this.priceSuffix,
    required this.counterpart,
    this.listingUnit = '',
    this.listingAvailable = 0,
    this.pricePerWeight = false,
    this.sellerDelivery = false,
    this.deliveryCost,
    this.deliveryRadiusKm,
    this.counterpartId,
    this.listingCoverUrl,
    this.messages = const [],
    this.messagesLoaded = false,
    this.unread = 0,
    this.lastText,
    this.lastMine = false,
    this.lastAt,
  });

  final String id;
  final String listingId;
  final String listingTitle;
  final String listingEmoji;
  final String listingColorKey;
  final String? listingCoverUrl;
  final double listingPrice;
  final String priceSuffix;

  /// Unidad de la publicación tal como la puso el vendedor: kg, tonelada, caja, cabeza…
  final String listingUnit;

  /// Cuánto hay disponible en esa unidad (no se puede ofertar por más).
  final double listingAvailable;

  /// El precio es por peso (por kilogramo): la oferta pregunta cuántos kilos quiere.
  final bool pricePerWeight;

  /// El vendedor puede llevar el pedido y cobra el viaje aparte.
  final bool sellerDelivery;
  final double? deliveryCost;
  final int? deliveryRadiusKm;

  final String counterpart;
  final String? counterpartId; // id del usuario del otro lado (para reportarlo)
  final List<ChatMessage> messages;
  final bool messagesLoaded;
  final int unread;
  final String? lastText;
  final bool lastMine;
  final DateTime? lastAt;

  /// Mayor id de servidor ya descargado (para pedir solo los nuevos con `after_id`).
  int? get lastServerId {
    int? max;
    for (final m in messages) {
      if (m.isLocal) continue;
      final v = int.tryParse(m.id);
      if (v != null && (max == null || v > max)) max = v;
    }
    return max;
  }

  Conversation copyWith({
    List<ChatMessage>? messages,
    bool? messagesLoaded,
    int? unread,
    String? lastText,
    bool? lastMine,
    DateTime? lastAt,
  }) =>
      Conversation(
        id: id,
        listingId: listingId,
        listingTitle: listingTitle,
        listingEmoji: listingEmoji,
        listingColorKey: listingColorKey,
        listingCoverUrl: listingCoverUrl,
        listingPrice: listingPrice,
        priceSuffix: priceSuffix,
        listingUnit: listingUnit,
        listingAvailable: listingAvailable,
        pricePerWeight: pricePerWeight,
        sellerDelivery: sellerDelivery,
        deliveryCost: deliveryCost,
        deliveryRadiusKm: deliveryRadiusKm,
        counterpart: counterpart,
        counterpartId: counterpartId,
        messages: messages ?? this.messages,
        messagesLoaded: messagesLoaded ?? this.messagesLoaded,
        unread: unread ?? this.unread,
        lastText: lastText ?? this.lastText,
        lastMine: lastMine ?? this.lastMine,
        lastAt: lastAt ?? this.lastAt,
      );
}
