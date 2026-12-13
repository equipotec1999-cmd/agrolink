import 'dart:typed_data';

import '../../catalog/domain/catalog.dart';
import 'listing_rules.dart';

/// Documento elegido en el teléfono, todavía sin subir (se sube al publicar).
class DraftDocument {
  const DraftDocument({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

/// Borrador de publicación. Se guarda como `draft` en backend y solo pasa a
/// `pending_review` cuando la completitud de campos obligatorios es 100%.
class ListingDraft {
  const ListingDraft({
    this.categoryId,
    this.productTypeId,
    this.title = '',
    this.description = '',
    this.price = '',
    this.priceType,
    this.quantity = '',
    this.unit = '',
    this.negotiable = false,
    this.isLot = false,
    this.attributes = const {},
    this.photos = const [],
    this.state = 'Yucatán',
    this.municipality = '',
    this.postalCode = '',
    this.documents = const [],
    this.lat,
    this.lng,
    this.quantityInTons = false,
    this.lotSize = '',
    this.lotUnit = '',
    this.headCount = '',
    this.avgWeight = '',
    this.sellerDelivery = false,
    this.deliveryCost = '',
    this.deliveryRadiusKm = '',
  });

  final String? categoryId;
  final String? productTypeId;
  final String title;
  final String description;
  final String price;
  final PriceType? priceType;
  final String quantity;
  // Unidad de venta que espera el backend (StoreListingRequest::unit, requerido,
  // p.ej. "cabeza", "kg", "lote"). El wizard antes no la pedía porque publicar
  // era puramente decorativo.
  final String unit;
  final bool negotiable;
  final bool isLot;
  final Map<String, String> attributes;
  // Rutas locales de archivo (image_picker) de las fotos elegidas, en orden.
  final List<String> photos;
  final String state;
  final String municipality;
  final String postalCode;
  final List<DraftDocument> documents;
  // Ubicación real del dispositivo (Fase 4: botón "usar mi ubicación actual").
  // Sin esto no se puede publicar — el backend exige lat/lng cuando no viene
  // de una Property ya registrada (regla del propio StoreListingRequest).
  final double? lat;
  final double? lng;
  // Al vender "por kg" el vendedor puede ingresar la cantidad en toneladas.
  // Se convierte a kg al enviar al backend (quantity × 1000). No viaja al API.
  final bool quantityInTons;

  // Venta por lote: qué trae CADA lote (p. ej. 20 animales, 500 kg, 30 cajas). Sin esto «por lote»
  // no dice nada. Viaja al API como primera línea de la descripción.
  final String lotSize;
  final String lotUnit;

  // Animales por kg: cuántos y su peso promedio; los kilos disponibles se calculan (cabezas × peso).
  final String headCount;
  final String avgWeight;

  // Entrega por el vendedor: si él puede llevar el pedido, cuánto cobra el viaje y hasta
  // cuántos km llega. El costo se cobra aparte del producto.
  final bool sellerDelivery;
  final String deliveryCost;
  final String deliveryRadiusKm;

  /// Falta el monto del viaje después de decir que sí lo lleva: no se puede publicar así.
  bool get deliveryIncomplete =>
      sellerDelivery && (double.tryParse(deliveryCost.trim().replaceAll(',', '')) == null);

  bool get _weighsByHead => priceType == PriceType.perKg && headCount.trim().isNotEmpty && avgWeight.trim().isNotEmpty;

  /// La modalidad de venta sale del tipo de precio (antes había un interruptor aparte que podía
  /// contradecirlo: «Por kilogramo» + «Venta por lote»).
  bool get saleIsLot => priceType == PriceType.perLot;

  /// Línea que describe el contenido del lote, o null si no aplica.
  String? get lotLine {
    if (!saleIsLot) return null;
    final n = lotSize.trim();
    final u = lotUnit.trim();
    if (n.isEmpty || u.isEmpty) return null;
    return 'Cada lote incluye: ${formatLotAmount(n)} $u.';
  }

  /// «Son 10 animales con peso promedio de 450 kg.» (animales por kg).
  String? get headLine {
    if (!_weighsByHead) return null;
    return 'Son ${formatLotAmount(headCount)} animales con peso promedio de ${formatLotAmount(avgWeight)} kg.';
  }

  /// Descripción que se manda: contenido del lote / cabezas (si aplica) y luego lo que escribió el vendedor.
  String get descriptionForApi {
    final lines = [lotLine, headLine].whereType<String>().toList();
    final body = description.trim();
    if (lines.isEmpty) return body;
    return body.isEmpty ? lines.join('\n') : '${lines.join('\n')}\n\n$body';
  }

  bool get hasLocation => lat != null && lng != null;

  /// Unidad que se manda al backend: la escrita o, si el tipo de precio ya la fija
  /// (por animal / kg / lote), la implícita. Antes, si el vendedor nunca tocaba el chip del
  /// tipo de precio (venía preseleccionado), la unidad quedaba vacía y el campo no aparecía:
  /// "Información básica" se quedaba en 5/6 y la publicación en 92 %.
  String get effectiveUnit {
    final u = unit.trim();
    if (u.isNotEmpty) return u;
    return switch (priceType) {
      PriceType.perAnimal => 'animal',
      PriceType.perKg => 'kg',
      PriceType.perLot => 'lote',
      _ => '',
    };
  }

  /// Cantidad final que se envía al backend (siempre en kg cuando el precio es por kg).
  double get quantityForApi {
    if (_weighsByHead) {
      return (double.tryParse(headCount) ?? 0) * (double.tryParse(avgWeight) ?? 0);
    }
    final n = double.tryParse(quantity) ?? 0;
    return quantityInTons ? n * 1000 : n;
  }

  ListingDraft copyWith({
    String? categoryId,
    String? title,
    String? description,
    String? price,
    PriceType? priceType,
    String? quantity,
    String? unit,
    bool? negotiable,
    bool? isLot,
    Map<String, String>? attributes,
    List<String>? photos,
    String? state,
    String? municipality,
    String? postalCode,
    List<DraftDocument>? documents,
    double? lat,
    double? lng,
    bool? quantityInTons,
    String? lotSize,
    String? lotUnit,
    String? headCount,
    String? avgWeight,
    bool? sellerDelivery,
    String? deliveryCost,
    String? deliveryRadiusKm,
  }) {
    return ListingDraft(
      categoryId: categoryId ?? this.categoryId,
      productTypeId: productTypeId,
      title: title ?? this.title,
      description: description ?? this.description,
      price: price ?? this.price,
      priceType: priceType ?? this.priceType,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      negotiable: negotiable ?? this.negotiable,
      isLot: isLot ?? this.isLot,
      attributes: attributes ?? this.attributes,
      photos: photos ?? this.photos,
      state: state ?? this.state,
      municipality: municipality ?? this.municipality,
      postalCode: postalCode ?? this.postalCode,
      documents: documents ?? this.documents,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      quantityInTons: quantityInTons ?? this.quantityInTons,
      lotSize: lotSize ?? this.lotSize,
      lotUnit: lotUnit ?? this.lotUnit,
      headCount: headCount ?? this.headCount,
      avgWeight: avgWeight ?? this.avgWeight,
      sellerDelivery: sellerDelivery ?? this.sellerDelivery,
      deliveryCost: deliveryCost ?? this.deliveryCost,
      deliveryRadiusKm: deliveryRadiusKm ?? this.deliveryRadiusKm,
    );
  }

  /// Cambiar de tipo reinicia los atributos (cada tipo tiene su propia ficha).
  ListingDraft withType(ProductType t) => ListingDraft(
        categoryId: t.categoryId,
        productTypeId: t.id,
        title: title,
        description: description,
        price: price,
        priceType: t.priceTypes.first,
        quantity: quantity,
        // La unidad, el lote y la ficha dependen del tipo: se empiezan de cero.
        unit: '',
        negotiable: negotiable,
        isLot: t.priceTypes.first == PriceType.perLot,
        photos: photos,
        state: state,
        municipality: municipality,
        postalCode: postalCode,
        documents: documents,
        lat: lat,
        lng: lng,
        quantityInTons: quantityInTons,
        // La entrega es del vendedor, no del tipo de producto: se conserva al cambiar de tipo.
        sellerDelivery: sellerDelivery,
        deliveryCost: deliveryCost,
        deliveryRadiusKm: deliveryRadiusKm,
      );
}

class CompletenessSection {
  const CompletenessSection(this.label, this.done, this.total, {this.optional = false});
  final String label;
  final int done;
  final int total;
  final bool optional;

  bool get complete => done >= total;
}

class Completeness {
  const Completeness(this.sections);
  final List<CompletenessSection> sections;

  List<CompletenessSection> get _required => sections.where((s) => !s.optional).toList();

  double get ratio {
    final total = _required.fold<int>(0, (a, s) => a + s.total);
    final done = _required.fold<int>(0, (a, s) => a + (s.done > s.total ? s.total : s.done));
    return total == 0 ? 0 : done / total;
  }

  bool get canPublish => _required.every((s) => s.complete);
}

String formatLotAmount(String n) {
  final v = double.tryParse(n);
  if (v == null) return n;
  return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}

double? _num(String v) => double.tryParse(v.trim().replaceAll(',', '.'));

/// Lo que falta en cada paso del asistente (vacío = puede avanzar). Mismo orden que los pasos:
/// 0 tipo · 1 lo básico · 2 ficha · 3 fotos · 4 ubicación.
List<String> stepIssues(int step, ListingDraft d, ProductType? type) {
  final out = <String>[];
  switch (step) {
    case 0:
      if (type == null) out.add('Elige qué vas a vender');
    case 1:
      if (d.title.trim().length < 8) out.add('Título de al menos 8 letras');
      if (d.priceType == null) out.add('Cómo se vende (por kg, por animal, por lote…)');
      if (d.priceType != PriceType.quote) {
        final price = _num(d.price);
        if (price == null || price <= 0) out.add('Precio mayor a 0');
      }
      if (weighsAnimals(d, type)) {
        final heads = _num(d.headCount);
        if (heads == null || heads <= 0 || heads != heads.roundToDouble()) out.add('Cuántos animales vendes (número entero)');
        final w = _num(d.avgWeight);
        if (w == null || w <= 0) {
          out.add('Peso promedio por animal');
        } else if (w > 1500) {
          out.add('Peso promedio: revisa el número (máx. 1,500 kg)');
        }
      } else {
        final qty = _num(d.quantity);
        if (qty == null || qty <= 0) {
          out.add(d.saleIsLot ? 'Cuántos lotes tienes' : 'Cantidad disponible');
        } else if ((d.priceType == PriceType.perAnimal || d.saleIsLot) && qty != qty.roundToDouble()) {
          out.add(d.saleIsLot ? 'Los lotes se cuentan en números enteros' : 'Los animales se cuentan en números enteros');
        }
      }
      if (d.effectiveUnit.isEmpty) out.add('Unidad de venta');
      if (d.saleIsLot) {
        final size = _num(d.lotSize);
        if (size == null || size <= 0) out.add('Cuánto trae cada lote');
        if (d.lotUnit.trim().isEmpty) out.add('En qué se mide cada lote');
      }
      // Dijo que él lo lleva: hace falta el monto del viaje (0 si lo lleva gratis).
      if (d.sellerDelivery && _num(d.deliveryCost) == null) {
        out.add('Cuánto cobras por llevarlo (0 si es gratis)');
      }
    case 2:
      for (final a in type?.attributes ?? const <AttributeDef>[]) {
        if (!attributeVisible(a, d, type)) continue;
        final label = attributeLabel(a, d, type);
        final v = (d.attributes[a.key] ?? '').trim();
        if (v.isEmpty) {
          if (a.required) out.add(label);
          continue;
        }
        if (a.type == AttributeDataType.select && !attributeOptions(a, d, type).contains(v)) {
          out.add('$label: «$v» ya no aplica, elige otra opción');
          continue;
        }
        if (a.type != AttributeDataType.number) continue;
        final n = _num(v);
        if (n == null) {
          out.add('$label: escribe solo números');
        } else if ((a.min != null && n < a.min!) || (a.max != null && a.max! > 0 && n > a.max!)) {
          out.add('$label: entre ${formatLotAmount('${a.min ?? 0}')} y ${formatLotAmount('${a.max}')}');
        } else if (a.key == 'pedido_minimo' && n > d.quantityForApi && d.quantityForApi > 0) {
          out.add('El pedido mínimo no puede ser mayor a lo disponible');
        } else if (a.key == 'bastidores_cria') {
          final total = _num(d.attributes['bastidores'] ?? '');
          if (total != null && n > total) out.add('Los bastidores con cría no pueden ser más que los bastidores');
        }
      }
    case 3:
      if (d.photos.isEmpty) out.add('Al menos una foto');
    case 4:
      if (!d.hasLocation) out.add('Tu ubicación (botón «Usar mi ubicación»)');
      if (d.municipality.trim().isEmpty) out.add('Municipio');
  }
  return out;
}

/// La misma regla vive en el backend (fuente de verdad); aquí solo guía al usuario.
Completeness evaluateDraft(ListingDraft d, ProductType? type) {
  final basicsIssues = stepIssues(1, d, type);
  final basicsTotal = 6 + (d.saleIsLot ? 2 : 0) + (weighsAnimals(d, type) ? 1 : 0);
  final basics = [
    for (var i = 0; i < basicsTotal; i++) i >= basicsIssues.length,
    if (d.productTypeId == null) false,
  ];
  final requiredAttrs = (type?.requiredAttributes ?? const <AttributeDef>[])
      .where((a) => attributeVisible(a, d, type))
      .toList();
  final filled = requiredAttrs.where((a) => (d.attributes[a.key] ?? '').trim().isNotEmpty).length;
  final attrsDone = type == null ? 0 : (requiredAttrs.isEmpty ? 1 : filled);

  return Completeness([
    CompletenessSection('Información básica', basics.where((b) => b).length, basics.length),
    CompletenessSection('Características', attrsDone, requiredAttrs.isEmpty ? 1 : requiredAttrs.length),
    CompletenessSection('Fotografías', d.photos.isEmpty ? 0 : 1, 1),
    CompletenessSection('Ubicación', (d.municipality.trim().isEmpty || !d.hasLocation) ? 0 : 1, 1),
    CompletenessSection('Documentación', d.documents.isNotEmpty ? 1 : 0, 1, optional: true),
  ]);
}
