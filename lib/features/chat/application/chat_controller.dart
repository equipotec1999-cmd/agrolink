import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../listings/domain/listing.dart';
import '../data/chat_repository.dart';
import '../domain/chat.dart';
import '../../../core/utils/poller.dart';

class ChatState {
  const ChatState({this.conversations = const [], this.loading = false, this.error});

  final List<Conversation> conversations;

  /// Primera carga de la bandeja en curso (los refrescos en segundo plano no la activan).
  final bool loading;

  /// Mensaje de error de la bandeja; solo se muestra si no hay nada que enseñar.
  final String? error;

  ChatState copyWith({List<Conversation>? conversations, bool? loading, Object? error = _keep}) => ChatState(
        conversations: conversations ?? this.conversations,
        loading: loading ?? this.loading,
        error: identical(error, _keep) ? this.error : error as String?,
      );

  static const _keep = Object();
}

/// Chat contra la API con polling (sin WebSockets por ahora: no cuestan nada y
/// funcionan en Render gratis). La bandeja se refresca cada 15 s mientras hay
/// sesión; la pantalla de una conversación pide mensajes nuevos cada pocos segundos.
class ChatController extends Notifier<ChatState> {
  static const _inboxEvery = Duration(seconds: 15);

  int _tmp = 0;
  String? _openId;

  @override
  ChatState build() {
    final user = ref.watch(authProvider);
    if (user == null) return const ChatState();

    final poller = Poller(_inboxEvery, refresh);
    ref.onDispose(poller.cancel);
    Future.microtask(() => refresh(initial: true));
    return const ChatState(loading: true);
  }

  Conversation? byId(String id) {
    for (final c in state.conversations) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _update(String id, Conversation Function(Conversation c) fn) {
    if (!ref.mounted) return;
    state = state.copyWith(conversations: [for (final c in state.conversations) c.id == id ? fn(c) : c]);
  }

  /// Marca qué conversación está abierta en pantalla: sus mensajes se leen al
  /// llegar, así que su contador de no leídos no debe volver a subir.
  void setOpen(String? id) => _openId = id;

  /// Baja la bandeja. Conserva los mensajes ya cargados de cada conversación.
  Future<void> refresh({bool initial = false}) async {
    if (ref.read(authProvider) == null) return;
    if (initial && ref.mounted) state = state.copyWith(loading: true, error: null);
    try {
      final fresh = await ref.read(chatRepositoryProvider).conversations();
      if (!ref.mounted) return;
      final old = {for (final c in state.conversations) c.id: c};
      state = ChatState(
        conversations: [
          for (final c in fresh)
            old[c.id] == null
                ? c
                : c.copyWith(
                    messages: old[c.id]!.messages,
                    messagesLoaded: old[c.id]!.messagesLoaded,
                    unread: c.id == _openId ? 0 : c.unread,
                  ),
        ],
      );
    } catch (e) {
      if (ref.mounted) state = state.copyWith(loading: false, error: '$e');
    }
  }

  /// Borra el chat para mí: sale de la bandeja de inmediato. Si el servidor falla, vuelve.
  Future<void> delete(String id) async {
    final before = state.conversations;
    state = state.copyWith(conversations: [for (final c in before) if (c.id != id) c]);
    try {
      await ref.read(chatRepositoryProvider).deleteConversation(id);
    } catch (e) {
      if (ref.mounted) state = state.copyWith(conversations: before);
      rethrow;
    }
  }

  /// Abre (o crea) la conversación ligada a una publicación. Lanza ApiException
  /// si el servidor la rechaza (p. ej. es tu propia publicación).
  Future<String> openFor(Listing l) async {
    final conv = await ref.read(chatRepositoryProvider).open(l.id);
    if (ref.mounted && byId(conv.id) == null) {
      state = state.copyWith(conversations: [conv, ...state.conversations]);
    }
    return conv.id;
  }

  /// Descarga mensajes: todos en la primera carga, solo los nuevos después (`after_id`).
  /// Devuelve false si falló (la pantalla decide si lo muestra; el polling lo ignora).
  Future<bool> loadMessages(String id) async {
    final conv = byId(id);
    if (conv == null) return false;
    try {
      final page = await ref.read(chatRepositoryProvider).messages(id, afterId: conv.lastServerId);
      if (!ref.mounted) return false;
      final incoming = page.messages;
      final offerById = {for (final o in page.offers) o.id: o};
      _update(id, (c) {
        final known = {for (final m in c.messages) m.id};
        final merged = [
          // Mensajes ya conocidos, con el estado de oferta más reciente del servidor.
          for (final m in c.messages.where((m) => !m.isLocal))
            m.offer != null && offerById[m.offer!.id] != null ? m.copyWith(offer: offerById[m.offer!.id]) : m,
          for (final m in incoming.where((m) => !known.contains(m.id)))
            m.offer != null && offerById[m.offer!.id] != null ? m.copyWith(offer: offerById[m.offer!.id]) : m,
        ]..sort((a, b) => (int.tryParse(a.id) ?? 0).compareTo(int.tryParse(b.id) ?? 0));
        // Los pendientes/fallidos siguen al final hasta que el servidor responda.
        final local = c.messages.where((m) => m.isLocal);
        return c.copyWith(messages: [...merged, ...local], messagesLoaded: true, unread: 0);
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Envío optimista: el mensaje aparece al instante como pendiente y se reemplaza
  /// por el del servidor; si falla queda marcado para reintentar.
  Future<void> sendText(String convId, String text) async {
    final conv = byId(convId);
    if (conv == null) return;
    final tmpId = 'tmp-${_tmp++}';
    final local = ChatMessage(id: tmpId, mine: true, at: DateTime.now(), text: text, pending: true);
    _update(convId, (c) => c.copyWith(
          messages: [...c.messages, local],
          lastText: text,
          lastMine: true,
          lastAt: local.at,
        ));
    await _deliver(convId, tmpId, text);
  }

  /// Envía una oferta. No es optimista: la acepta el servidor o no existe. Devuelve el
  /// mensaje de error para mostrar (null si salió bien).
  Future<String?> sendOffer(String convId, double amount, double quantity, {bool delivery = false}) async {
    try {
      final sent = await ref
          .read(chatRepositoryProvider)
          .sendOffer(convId, amount: amount, quantity: quantity, delivery: delivery);
      _update(convId, (c) {
        final exists = c.messages.any((m) => m.id == sent.id);
        // Si había una oferta abierta de la otra persona, el servidor la pasó a "contraofertada".
        final messages = [
          for (final m in c.messages)
            if (m.offer != null && m.offer!.status.isOpen && !m.mine && !exists)
              m.copyWith(offer: m.offer!.copyWith(status: OfferStatus.countered))
            else
              m,
          if (!exists) sent,
        ]..sort(_byServerOrder);
        return c.copyWith(messages: messages, lastText: 'Oferta', lastMine: true, lastAt: sent.at);
      });
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// Comparte una ubicación. No es optimista (hay que confirmar que llegó, porque
  /// de eso depende la entrega). Devuelve el error para mostrar (null si salió bien).
  Future<String?> sendLocation(String convId, double lat, double lng, {String? label}) async {
    try {
      final sent = await ref.read(chatRepositoryProvider).sendLocation(convId, lat: lat, lng: lng, label: label);
      _update(convId, (c) {
        final exists = c.messages.any((m) => m.id == sent.id);
        final messages = [...c.messages, if (!exists) sent]..sort(_byServerOrder);
        return c.copyWith(messages: messages, lastText: 'Ubicación compartida', lastMine: true, lastAt: sent.at);
      });
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// action: 'accept' | 'reject' | 'cancel'. Devuelve el error para mostrar (null si salió bien).
  Future<String?> respondOffer(String convId, String offerId, String action) async {
    try {
      final updated = await ref.read(chatRepositoryProvider).respondOffer(offerId, action);
      _update(convId, (c) => c.copyWith(
            messages: [for (final m in c.messages) m.offer?.id == offerId ? m.copyWith(offer: updated) : m],
          ));
      return null;
    } catch (e) {
      // 422 típico: la oferta ya cambió de estado (la otra persona respondió antes).
      loadMessages(convId);
      return '$e';
    }
  }

  Future<void> retry(String convId, String tmpId) async {
    final msg = byId(convId)?.messages.where((m) => m.id == tmpId).firstOrNull;
    if (msg == null) return;
    _update(convId, (c) => c.copyWith(
          messages: [for (final m in c.messages) m.id == tmpId ? m.copyWith(pending: true, failed: false) : m],
        ));
    await _deliver(convId, tmpId, msg.text);
  }

  Future<void> _deliver(String convId, String tmpId, String text) async {
    try {
      final sent = await ref.read(chatRepositoryProvider).send(convId, text);
      _update(convId, (c) {
        // El polling pudo traer ya este mensaje antes de que llegara la respuesta del POST.
        final alreadyThere = c.messages.any((m) => m.id == sent.id);
        final rest = c.messages.where((m) => m.id != tmpId);
        return c.copyWith(messages: [...rest, if (!alreadyThere) sent]
          ..sort(_byServerOrder));
      });
    } catch (_) {
      _update(convId, (c) => c.copyWith(
            messages: [for (final m in c.messages) m.id == tmpId ? m.copyWith(pending: false, failed: true) : m],
          ));
    }
  }

  /// Confirmados por id; los locales (aún sin id de servidor) siempre al final.
  static int _byServerOrder(ChatMessage a, ChatMessage b) {
    if (a.isLocal != b.isLocal) return a.isLocal ? 1 : -1;
    if (a.isLocal) return 0;
    return (int.tryParse(a.id) ?? 0).compareTo(int.tryParse(b.id) ?? 0);
  }
}

final chatProvider = NotifierProvider<ChatController, ChatState>(ChatController.new);

final conversationProvider = Provider.family<Conversation?, String>((ref, id) {
  for (final c in ref.watch(chatProvider).conversations) {
    if (c.id == id) return c;
  }
  return null;
});

final unreadCountProvider = Provider<int>(
  (ref) => ref.watch(chatProvider).conversations.fold(0, (sum, c) => sum + c.unread),
);
