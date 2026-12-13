import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../catalog/domain/catalog.dart';
import '../domain/listing_draft.dart';

/// Borrador de publicación guardado en el teléfono (con copia de sus fotos y documentos).
/// Se borra solo a los [LocalDraftsRepository.days] días de creado.
class SavedDraft {
  const SavedDraft({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.step,
    required this.draft,
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int step;
  final ListingDraft draft;

  DateTime get expiresAt => createdAt.add(const Duration(days: LocalDraftsRepository.days));

  int get daysLeft {
    final m = expiresAt.difference(DateTime.now()).inMinutes;
    return m <= 0 ? 0 : (m / (24 * 60)).ceil();
  }
}

class LocalDraftsRepository {
  LocalDraftsRepository({Future<Directory> Function()? baseDir}) : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  static const days = 7;
  final Future<Directory> Function() _baseDir;

  Future<Directory> _root() async {
    final dir = Directory('${(await _baseDir()).path}/borradores');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Borradores vigentes, el más reciente primero. Los vencidos se borran aquí mismo.
  Future<List<SavedDraft>> list() async {
    final root = await _root();
    final out = <SavedDraft>[];
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      final meta = File('${entry.path}/draft.json');
      try {
        if (!await meta.exists()) {
          await entry.delete(recursive: true);
          continue;
        }
        final saved = await _read(entry.path, jsonDecode(await meta.readAsString()) as Map<String, dynamic>);
        if (saved.daysLeft <= 0) {
          await entry.delete(recursive: true);
        } else {
          out.add(saved);
        }
      } catch (_) {
        // Un borrador dañado no debe tumbar la lista.
        continue;
      }
    }
    out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return out;
  }

  /// Guarda (o actualiza) un borrador. Copia fotos y documentos a su carpeta para que no se
  /// pierdan cuando el sistema limpie la caché del selector de imágenes.
  Future<String> save(ListingDraft draft, {String? id, int step = 0}) async {
    final root = await _root();
    final draftId = id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final dir = Directory('${root.path}/$draftId');
    final photosDir = Directory('${dir.path}/fotos');
    final docsDir = Directory('${dir.path}/documentos');
    await photosDir.create(recursive: true);
    await docsDir.create(recursive: true);

    DateTime createdAt = DateTime.now();
    final metaFile = File('${dir.path}/draft.json');
    if (await metaFile.exists()) {
      try {
        final old = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
        createdAt = DateTime.tryParse(old['created_at'] as String? ?? '') ?? createdAt;
      } catch (_) {}
    }

    final photos = <String>[];
    for (var i = 0; i < draft.photos.length; i++) {
      final src = File(draft.photos[i]);
      if (draft.photos[i].startsWith(photosDir.path)) {
        photos.add(draft.photos[i]);
      } else if (await src.exists()) {
        final name = src.uri.pathSegments.last;
        final copy = await src.copy('${photosDir.path}/${DateTime.now().microsecondsSinceEpoch}_$name');
        photos.add(copy.path);
      }
    }
    // Fotos que se quitaron del borrador.
    await for (final f in photosDir.list()) {
      if (f is File && !photos.contains(f.path)) await f.delete();
    }

    await for (final f in docsDir.list()) {
      if (f is File) await f.delete();
    }
    final docs = <Map<String, String>>[];
    for (var i = 0; i < draft.documents.length; i++) {
      final d = draft.documents[i];
      final file = File('${docsDir.path}/${i}_${d.name}');
      await file.writeAsBytes(d.bytes);
      docs.add({'name': d.name, 'path': file.path});
    }

    await metaFile.writeAsString(jsonEncode({
      'created_at': createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      'step': step,
      'draft': draftToJson(draft, photos: photos),
      'documents': docs,
    }));
    return draftId;
  }

  Future<void> delete(String id) async {
    final dir = Directory('${(await _root()).path}/$id');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<SavedDraft> _read(String dirPath, Map<String, dynamic> j) async {
    final docs = <DraftDocument>[];
    for (final d in (j['documents'] as List<dynamic>? ?? const [])) {
      final m = d as Map<String, dynamic>;
      final f = File(m['path'] as String);
      if (await f.exists()) docs.add(DraftDocument(name: m['name'] as String, bytes: await f.readAsBytes()));
    }
    return SavedDraft(
      id: dirPath.split(Platform.pathSeparator).last.split('/').last,
      createdAt: DateTime.parse(j['created_at'] as String),
      updatedAt: DateTime.tryParse(j['updated_at'] as String? ?? '') ?? DateTime.now(),
      step: (j['step'] as num?)?.toInt() ?? 0,
      draft: draftFromJson(j['draft'] as Map<String, dynamic>, documents: docs),
    );
  }
}

Map<String, dynamic> draftToJson(ListingDraft d, {List<String>? photos}) => {
      'category_id': d.categoryId,
      'product_type_id': d.productTypeId,
      'title': d.title,
      'description': d.description,
      'price': d.price,
      'price_type': d.priceType?.name,
      'quantity': d.quantity,
      'unit': d.unit,
      'negotiable': d.negotiable,
      'is_lot': d.isLot,
      'attributes': d.attributes,
      'photos': photos ?? d.photos,
      'state': d.state,
      'municipality': d.municipality,
      'postal_code': d.postalCode,
      'lat': d.lat,
      'lng': d.lng,
      'quantity_in_tons': d.quantityInTons,
      'lot_size': d.lotSize,
      'lot_unit': d.lotUnit,
      'head_count': d.headCount,
      'avg_weight': d.avgWeight,
      'seller_delivery': d.sellerDelivery,
      'delivery_cost': d.deliveryCost,
      'delivery_radius_km': d.deliveryRadiusKm,
    };

ListingDraft draftFromJson(Map<String, dynamic> j, {List<DraftDocument> documents = const []}) {
  final pt = j['price_type'] as String?;
  return ListingDraft(
    categoryId: j['category_id'] as String?,
    productTypeId: j['product_type_id'] as String?,
    title: j['title'] as String? ?? '',
    description: j['description'] as String? ?? '',
    price: j['price'] as String? ?? '',
    priceType: pt == null ? null : PriceType.values.where((p) => p.name == pt).firstOrNull,
    quantity: j['quantity'] as String? ?? '',
    unit: j['unit'] as String? ?? '',
    negotiable: j['negotiable'] == true,
    isLot: j['is_lot'] == true,
    attributes: {
      for (final e in ((j['attributes'] as Map<String, dynamic>?) ?? const {}).entries) e.key: '${e.value}',
    },
    photos: [for (final p in (j['photos'] as List<dynamic>? ?? const [])) '$p'],
    state: j['state'] as String? ?? 'Yucatán',
    municipality: j['municipality'] as String? ?? '',
    postalCode: j['postal_code'] as String? ?? '',
    documents: documents,
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
    quantityInTons: j['quantity_in_tons'] == true,
    lotSize: j['lot_size'] as String? ?? '',
    lotUnit: j['lot_unit'] as String? ?? '',
    headCount: j['head_count'] as String? ?? '',
    avgWeight: j['avg_weight'] as String? ?? '',
    sellerDelivery: j['seller_delivery'] == true,
    deliveryCost: j['delivery_cost'] as String? ?? '',
    deliveryRadiusKm: j['delivery_radius_km'] as String? ?? '',
  );
}

/// ¿Tiene algo que valga la pena guardar?
bool draftHasContent(ListingDraft d) =>
    d.categoryId != null ||
    d.productTypeId != null ||
    d.title.trim().isNotEmpty ||
    d.description.trim().isNotEmpty ||
    d.photos.isNotEmpty;

final localDraftsRepositoryProvider = Provider<LocalDraftsRepository>((ref) => LocalDraftsRepository());

final localDraftsProvider = FutureProvider.autoDispose<List<SavedDraft>>(
  // En la web no hay carpeta de la app: los borradores solo viven en el teléfono.
  (ref) => kIsWeb ? Future.value(const <SavedDraft>[]) : ref.watch(localDraftsRepositoryProvider).list(),
);
