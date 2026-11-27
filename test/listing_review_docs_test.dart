import 'dart:convert';
import 'dart:typed_data';

import 'package:agrolink/core/network/api_client.dart';
import 'package:agrolink/core/network/token_storage.dart';
import 'package:agrolink/features/listings/domain/listing_draft.dart';
import 'package:agrolink/features/my_listings/data/my_listings_repository.dart';
import 'package:agrolink/features/verification/data/verification_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Tokens implements TokenStorage {
  @override
  Future<void> save(String t) async {}
  @override
  Future<String?> read() async => 'tok';
  @override
  Future<void> clear() async {}
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

MyListing _item(String status, {List<dynamic> docs = const []}) => MyListing.fromJson({
      'id': 1,
      'title': 'Borregos',
      'status': status,
      'documents': docs,
    });

void main() {
  test('archivadas y vencidas se pueden reactivar; publicadas no', () {
    expect(_item('archivada').canReactivate, isTrue);
    expect(_item('vencida').canReactivate, isTrue);
    expect(_item('publicada').canReactivate, isFalse);
    expect(_item('rechazada').canReactivate, isFalse);
  });

  test('lee los documentos de la publicación propia', () {
    final it = _item('publicada', docs: [
      {'id': 7, 'name': 'guia.pdf', 'status': 'verified', 'url': 'https://x/doc'},
    ]);
    expect(it.documents.single.name, 'guia.pdf');
    expect(it.documents.single.statusLabel, 'Verificado');
    expect(it.documents.single.url, 'https://x/doc');
  });

  test('un documento en el borrador cuenta para la completitud', () {
    final d = ListingDraft(documents: [DraftDocument(name: 'a.pdf', bytes: Uint8List(3))]);
    expect(d.documents.length, 1);
    expect(const ListingDraft().documents, isEmpty);
  });

  test('editar avisa cuando la publicación regresó a revisión', () async {
    final api = ApiClient(
      tokenStorage: _Tokens(),
      baseUrl: 'http://test/api',
      client: MockClient((req) async => _json({'data': {'id': 1}, 'sent_to_review': req.body.contains('title')})),
    );
    final repo = ApiMyListingsRepository(api);
    expect(await repo.update('1', title: 'Nuevo'), isTrue);
    expect(await repo.update('1', price: 10), isFalse);
  });

  test('subir documento manda multipart con el archivo', () async {
    late http.BaseRequest seen;
    final api = ApiClient(
      tokenStorage: _Tokens(),
      baseUrl: 'http://test/api',
      client: MockClient.streaming((req, body) async {
        seen = req;
        await body.drain<void>();
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode({'data': {'id': 3, 'name': 'guia.pdf', 'status': 'pendiente'}}))),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final doc = await ApiMyListingsRepository(api)
        .uploadDocument('1', DraftDocument(name: 'guia.pdf', bytes: Uint8List.fromList([1, 2, 3])));
    expect(seen.url.path, '/api/listings/1/documents');
    expect(seen.headers['content-type'], startsWith('multipart/form-data'));
    expect(doc.status, 'pendiente');
  });

  test('el estado de verificación trae el aviso de felicitación pendiente', () async {
    final api = ApiClient(
      tokenStorage: _Tokens(),
      baseUrl: 'http://test/api',
      client: MockClient((_) async => _json({
            'data': {
              'is_verified': true,
              'congrats_pending': true,
              'request': {'status': 'aprobada'},
            },
          })),
    );
    final s = await ApiVerificationRepository(api).status();
    expect(s.isVerified, isTrue);
    expect(s.congratsPending, isTrue);
  });

  test('lee fotos y vencimiento del borrador', () {
    final draft = MyListing.fromJson({
      'id': 2,
      'title': 'x',
      'status': 'borrador',
      'media': [
        {'id': 5, 'url': 'https://x/a.jpg'},
        {'id': 6, 'url': 'https://x/b.jpg'},
      ],
      'draft_expires_at': DateTime.now().add(const Duration(days: 3, hours: 1)).toUtc().toIso8601String(),
    });
    expect(draft.photos.map((p) => p.id), ['5', '6']);
    expect(draft.coverUrl, 'https://x/a.jpg');
    expect(draft.draftDaysLeft, 4);
    expect(_item('publicada').draftDaysLeft, isNull);
  });

  test('reordenar manda los ids como números', () async {
    late http.Request seen;
    final api = ApiClient(
      tokenStorage: _Tokens(),
      baseUrl: 'http://test/api',
      client: MockClient((req) async {
        seen = req;
        return _json({'data': []});
      }),
    );
    await ApiMyListingsRepository(api).reorderPhotos('9', ['6', '5']);
    expect(seen.url.path, '/api/listings/9/media/order');
    expect(jsonDecode(seen.body), {'ids': [6, 5]});
  });
}
