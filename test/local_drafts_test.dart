import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:agrolink/features/catalog/domain/catalog.dart';
import 'package:agrolink/features/listings/data/local_drafts.dart';
import 'package:agrolink/features/listings/domain/listing_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late LocalDraftsRepository repo;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('borradores');
    repo = LocalDraftsRepository(baseDir: () async => tmp);
  });
  tearDown(() => tmp.delete(recursive: true));

  test('guarda, lista, actualiza y borra un borrador con foto y documento', () async {
    final photo = File('${tmp.path}/cache.jpg')..writeAsBytesSync([1, 2, 3]);
    final draft = ListingDraft(
      title: 'Becerros',
      price: '1500',
      priceType: PriceType.perAnimal,
      attributes: const {'raza': 'Brahman'},
      photos: [photo.path],
      documents: [DraftDocument(name: 'guia.pdf', bytes: Uint8List.fromList([9, 9]))],
      lat: 21.1,
      lng: -88.1,
    );

    final id = await repo.save(draft, step: 3);
    photo.deleteSync(); // el sistema limpia la caché: el borrador conserva su copia

    var list = await repo.list();
    expect(list, hasLength(1));
    final saved = list.single;
    expect(saved.step, 3);
    expect(saved.daysLeft, 7);
    expect(saved.draft.title, 'Becerros');
    expect(saved.draft.priceType, PriceType.perAnimal);
    expect(saved.draft.attributes['raza'], 'Brahman');
    expect(File(saved.draft.photos.single).existsSync(), isTrue);
    expect(saved.draft.documents.single.name, 'guia.pdf');
    expect(saved.draft.lat, 21.1);

    await repo.save(saved.draft.copyWith(title: 'Becerros Brahman'), id: id, step: 4);
    list = await repo.list();
    expect(list.single.draft.title, 'Becerros Brahman');
    expect(list.single.step, 4);

    await repo.delete(id);
    expect(await repo.list(), isEmpty);
  });

  test('los borradores de más de 7 días se borran solos', () async {
    final id = await repo.save(const ListingDraft(title: 'Viejo'));
    final meta = File('${tmp.path}/borradores/$id/draft.json');
    final j = jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>;
    j['created_at'] = DateTime.now().subtract(const Duration(days: 8)).toIso8601String();
    meta.writeAsStringSync(jsonEncode(j));

    expect(await repo.list(), isEmpty);
    expect(Directory('${tmp.path}/borradores/$id').existsSync(), isFalse);
  });

  test('un borrador vacío no se ofrece guardar', () {
    expect(draftHasContent(const ListingDraft()), isFalse);
    expect(draftHasContent(const ListingDraft(title: 'x')), isTrue);
  });
}
