import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../domain/operation.dart';

abstract interface class OperationsRepository {
  Future<List<Operation>> mine(OperationRole role);
  Future<Operation> detail(String id);
  Future<Operation> transition(String id, OperationStatus to, {String? reason});

  /// El vendedor escribe el PIN del comprador para confirmar la entrega.
  Future<Operation> deliver(String id, String pin);

  /// El comprador genera un PIN nuevo.
  Future<Operation> regeneratePin(String id);

  /// El comprador paga. El dinero queda retenido hasta que los dos confirmen la entrega.
  Future<Operation> pay(String id, PaymentMethod method, {String? reference});

  /// Cada quien escribe el código del OTRO para confirmar la entrega. Con el segundo
  /// código la operación se cierra y el pago se le libera al vendedor menos la comisión.
  Future<Operation> confirmCode(String id, String code);

  /// El vendedor genera un código de cobro nuevo.
  Future<Operation> regenerateCollectionCode(String id);

  /// Abre una disputa (motivo de [disputeReasons] + qué pasó).
  Future<Operation> openDispute(String id, String reason, String description);

  /// La otra parte da su versión.
  Future<Operation> replyDispute(String id, String text);

  /// [scores] usa las claves del API (accuracy, fulfillment, communication, payment, reception).
  Future<void> review(String id, Map<String, int> scores, String? comment);
}

final operationsRepositoryProvider = Provider<OperationsRepository>(
  (ref) => throw UnimplementedError('operationsRepositoryProvider debe sobreescribirse en main.dart'),
);

class ApiOperationsRepository implements OperationsRepository {
  ApiOperationsRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Operation>> mine(OperationRole role) async {
    final response = await _client.get(
      '/operations',
      query: {'role': role == OperationRole.buyer ? 'buyer' : 'seller'},
    ) as Map<String, dynamic>;
    return (response['data'] as List<dynamic>).map((raw) => _fromJson(raw as Map<String, dynamic>)).toList();
  }

  @override
  Future<Operation> detail(String id) async {
    final response = await _client.get('/operations/$id') as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> transition(String id, OperationStatus to, {String? reason}) async {
    final response = await _client.post('/operations/$id/transition', body: {
      'status': to.wire,
      if (reason != null) 'reason': reason,
    }) as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> deliver(String id, String pin) async {
    final response = await _client.post('/operations/$id/deliver', body: {'pin': pin}) as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> regeneratePin(String id) async {
    final response = await _client.post('/operations/$id/pin') as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> pay(String id, PaymentMethod method, {String? reference}) async {
    final response = await _client.post('/operations/$id/pay', body: {
      'method': method.wire,
      if (reference != null && reference.trim().isNotEmpty) 'reference': reference.trim(),
    }) as Map<String, dynamic>;
    // Esta ruta responde {payment, operation}: lo que la app necesita es la operación al día.
    final data = response['data'] as Map<String, dynamic>;
    return _fromJson(data['operation'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> confirmCode(String id, String code) async {
    final response = await _client.post('/operations/$id/confirm', body: {'code': code}) as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> regenerateCollectionCode(String id) async {
    final response = await _client.post('/operations/$id/collection-pin') as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> openDispute(String id, String reason, String description) async {
    final response = await _client.post('/operations/$id/dispute', body: {
      'reason': reason,
      'description': description,
    }) as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<Operation> replyDispute(String id, String text) async {
    final response = await _client.post('/operations/$id/dispute/reply', body: {'text': text}) as Map<String, dynamic>;
    return _fromJson(response['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> review(String id, Map<String, int> scores, String? comment) async {
    await _client.post('/operations/$id/review', body: {
      ...scores,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
  }

  Dispute? _dispute(Map<String, dynamic>? d) => d == null
      ? null
      : Dispute(
          id: '${d['id']}',
          open: d['status'] == 'abierta',
          reasonLabel: d['reason_label'] as String? ?? disputeReasons[d['reason']] ?? 'Problema con la operación',
          description: d['description'] as String? ?? '',
          response: d['response'] as String?,
          openedByMe: d['opened_by_me'] == true,
          canReply: d['can_reply'] == true,
          decision: d['decision'] as String?,
          resolutionNote: d['resolution_note'] as String?,
          createdAt: DateTime.tryParse('${d['created_at']}')?.toLocal() ?? DateTime.now(),
        );

  Payment? _payment(Map<String, dynamic>? p) => p == null
      ? null
      : Payment(
          id: '${p['id']}',
          productAmount: double.tryParse('${p['product_amount']}') ?? 0,
          deliveryAmount: double.tryParse('${p['delivery_amount']}') ?? 0,
          total: double.tryParse('${p['total']}') ?? 0,
          commission: double.tryParse('${p['commission']}') ?? 0,
          commissionRate: double.tryParse('${p['commission_rate']}') ?? 0,
          sellerAmount: double.tryParse('${p['seller_amount']}') ?? 0,
          status: '${p['status']}',
          method: PaymentMethod.fromWire('${p['method']}'),
          escrow: p['escrow'] == true,
          reference: p['reference'] as String?,
          heldAt: DateTime.tryParse('${p['held_at']}')?.toLocal(),
          releasedAt: DateTime.tryParse('${p['released_at']}')?.toLocal(),
          refundedAt: DateTime.tryParse('${p['refunded_at']}')?.toLocal(),
        );

  PaymentQuote? _quote(Map<String, dynamic>? q) => q == null
      ? null
      : PaymentQuote(
          productAmount: double.tryParse('${q['product_amount']}') ?? 0,
          deliveryAmount: double.tryParse('${q['delivery_amount']}') ?? 0,
          total: double.tryParse('${q['total']}') ?? 0,
          commission: double.tryParse('${q['commission']}') ?? 0,
          commissionRate: double.tryParse('${q['commission_rate']}') ?? 0,
          sellerAmount: double.tryParse('${q['seller_amount']}') ?? 0,
        );

  Operation _fromJson(Map<String, dynamic> json) {
    final listing = json['listing'] as Map<String, dynamic>;
    final other = json['other_user'] as Map<String, dynamic>;
    return Operation(
      id: '${json['id']}',
      status: OperationStatus.fromWire('${json['status']}'),
      role: json['my_role'] == 'seller' ? OperationRole.seller : OperationRole.buyer,
      total: double.tryParse('${json['total']}') ?? 0,
      quantity: double.tryParse('${json['quantity']}') ?? 0,
      unitPrice: double.tryParse('${json['unit_price']}') ?? 0,
      conversationId: '${json['conversation_id']}',
      listingId: '${listing['id']}',
      listingTitle: listing['title'] as String? ?? '',
      unit: listing['unit'] as String? ?? '',
      coverUrl: listing['cover_url'] as String?,
      counterpart: other['name'] as String? ?? '',
      createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal() ?? DateTime.now(),
      counterpartId: '${other['id']}',
      actions: ((json['actions'] as List<dynamic>?) ?? const []).map((a) => OperationStatus.fromWire('$a')).toList(),
      canReview: json['can_review'] == true,
      reviewed: json['reviewed'] == true,
      deliveryPin: json['delivery_pin'] as String?,
      canDeliver: json['can_deliver'] == true,
      pinLocked: json['pin_locked'] == true,
      canCancel: json['can_cancel'] == true,
      cancelReason: json['cancel_reason'] as String?,
      canDispute: json['can_dispute'] == true,
      dispute: _dispute(json['dispute'] as Map<String, dynamic>?),
      sellerDelivery: json['seller_delivery'] == true,
      deliveryCost: double.tryParse('${json['delivery_cost']}') ?? 0,
      grandTotal: double.tryParse('${json['grand_total']}') ?? 0,
      payment: _payment(json['payment'] as Map<String, dynamic>?),
      paymentQuote: _quote(json['payment_quote'] as Map<String, dynamic>?),
      canPay: json['can_pay'] == true,
      escrow: json['escrow'] == true,
      iConfirmed: json['i_confirmed'] == true,
      otherConfirmed: json['other_confirmed'] == true,
      collectionCode: json['collection_code'] as String?,
      canConfirm: json['can_confirm'] == true,
      collectionCodeLocked: json['collection_code_locked'] == true,
      events: ((json['events'] as List<dynamic>?) ?? const []).map((raw) {
        final e = raw as Map<String, dynamic>;
        return OperationEvent(
          status: OperationStatus.fromWire('${e['status']}'),
          at: DateTime.tryParse('${e['created_at']}')?.toLocal() ?? DateTime.now(),
          note: e['note'] as String?,
        );
      }).toList(),
    );
  }
}

/// Mis compras / mis ventas. autoDispose: se vuelve a pedir cada vez que se abre la pantalla.
final operationsProvider = FutureProvider.autoDispose.family<List<Operation>, OperationRole>(
  (ref, role) => ref.watch(operationsRepositoryProvider).mine(role),
);

final operationDetailProvider = FutureProvider.autoDispose.family<Operation, String>(
  (ref, id) => ref.watch(operationsRepositoryProvider).detail(id),
);
