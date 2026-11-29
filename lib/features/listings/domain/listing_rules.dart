import '../../catalog/domain/catalog.dart';
import 'listing_draft.dart';

/// Reglas de coherencia del asistente de publicar: qué se pregunta, en qué paso y con qué opciones,
/// para que ningún dato se pida dos veces ni se contradiga con otro.
///
/// Redundancias que resuelve (auditoría por tipo y forma de venta):
///  - Forma de venta ↔ modalidad: «Por lote» ES la venta por lote (no hay interruptor aparte).
///  - Unidad ↔ Presentación / Contenedor: si vendes por «caja», «cubeta», «frasco 1 kg» o «charola»,
///    la presentación (o el contenedor) ya quedó dicha; la ficha no la vuelve a pedir.
///  - Animales por kg: se piden cabezas y peso promedio y la app calcula los kilos (antes eran
///    «cantidad en kg» + «peso» por separado y no cuadraban).
///  - Lote de animales: cada lote se mide en animales; peso y edad pasan a ser promedios.
///  - Sexo ↔ reproducción: un macho no puede estar «gestante» ni tener partos o producción de leche;
///    un castrado no tiene estado reproductivo.
///  - Salud: «Sano» no pide enfermedades ni tratamientos.
///  - Pedido mínimo (en kg en el catálogo): solo al vender por kg.
///  - Patrón de injerto: solo si la planta está injertada. Disciplina: no para caballos sin domar.

bool isAnimal(ProductType? t) => t?.categoryId == 'animales';

bool _isHarvest(ProductType t) => t.id == 'chiles' || t.id == 'frutas' || t.id == 'hortalizas';

/// Animales vendidos por kg: cabezas × peso promedio (sin capturar los kilos a mano).
bool weighsAnimals(ListingDraft d, ProductType? t) => isAnimal(t) && d.priceType == PriceType.perKg;

/// Unidades para «por unidad» y «cotización».
List<String> unitChoices(ProductType t, PriceType? p) {
  if (isAnimal(t)) return const ['animal'];
  return switch (t.id) {
    'miel' => p == PriceType.perUnit ? const ['cubeta', 'frasco 1 kg', 'frasco 500 g'] : const ['kg', 'cubeta', 'frasco 1 kg', 'frasco 500 g'],
    'colmenas' => const ['colmena'],
    'nucleos' => const ['núcleo'],
    'reinas' => const ['reina'],
    'plantas' => const ['planta', 'charola'],
    'botas' => const ['par'],
    _ when _isHarvest(t) => const ['kg', 'tonelada', 'caja', 'arpilla', 'saco de 1 ton'],
    _ => const ['pieza'],
  };
}

/// En qué se mide lo que trae cada lote.
List<String> lotUnits(ProductType t) {
  if (isAnimal(t)) return const ['animales'];
  return switch (t.id) {
    'miel' => const ['kg', 'cubetas', 'frascos de 1 kg', 'frascos de 500 g'],
    'colmenas' => const ['colmenas'],
    'nucleos' => const ['núcleos'],
    'reinas' => const ['reinas'],
    'plantas' => const ['plantas', 'charolas'],
    'botas' => const ['pares'],
    _ when _isHarvest(t) => const ['kg', 'cajas', 'arpillas', 'sacos de 1 ton'],
    _ => const ['piezas'],
  };
}

/// Lo que una unidad ya dice de la ficha: «caja» → Presentación = Caja; «charola» → Contenedor = Charola.
Map<String, String> unitAnswers(ProductType t, String unit) {
  final u = unit.trim().toLowerCase();
  if (u.isEmpty) return const {};
  if (_isHarvest(t)) {
    final v = switch (u) {
      'caja' || 'cajas' => 'Caja',
      'arpilla' || 'arpillas' => 'Arpilla',
      'saco de 1 ton' || 'sacos de 1 ton' => 'Saco (1 ton)',
      _ => null,
    };
    return v == null ? const {} : {'presentacion_cosecha': v};
  }
  if (t.id == 'miel') {
    final v = switch (u) {
      'cubeta' || 'cubetas' => 'Cubeta',
      'frasco 1 kg' || 'frascos de 1 kg' => 'Frasco 1 kg',
      'frasco 500 g' || 'frascos de 500 g' => 'Frasco 500 g',
      _ => null,
    };
    return v == null ? const {} : {'presentacion_miel': v};
  }
  if (t.id == 'plantas' && (u == 'charola' || u == 'charolas')) return const {'contenedor': 'Charola'};
  return const {};
}

/// Atributos que ya quedaron contestados en «Lo básico» (clave → valor).
Map<String, String> answeredInBasics(ListingDraft d, ProductType? t) {
  if (t == null) return const {};
  return {
    ...unitAnswers(t, d.unit),
    if (d.saleIsLot) ...unitAnswers(t, d.lotUnit),
    if (weighsAnimals(d, t) && d.avgWeight.trim().isNotEmpty) 'peso': d.avgWeight.trim(),
  };
}

/// ¿Hay más de un animal/pieza? (cambia «Peso» por «Peso promedio» y permite sexo «Mixto»).
bool isGroup(ListingDraft d, ProductType? t) {
  if (d.saleIsLot) return true;
  final n = weighsAnimals(d, t) ? double.tryParse(d.headCount) : double.tryParse(d.quantity);
  return (n ?? 0) > 1;
}

String _sex(ListingDraft d) => d.attributes['sexo'] ?? d.attributes['sexo_equino'] ?? '';

/// ¿Se muestra este atributo con lo capturado hasta ahora?
bool attributeVisible(AttributeDef a, ListingDraft d, ProductType? t) {
  if (answeredInBasics(d, t).containsKey(a.key)) return false;
  final sex = _sex(d);
  final male = sex == 'Macho' || sex == 'Macho castrado';
  return switch (a.key) {
    'pedido_minimo' => d.priceType == PriceType.perKg,
    'estado_reproductivo' => sex != 'Macho castrado',
    'partos' || 'leche_litros' => !male,
    'enfermedades' || 'tratamientos' =>
      (d.attributes['estado_sanitario'] ?? '').isNotEmpty && d.attributes['estado_sanitario'] != 'Sano',
    'disciplina' => d.attributes['entrenamiento'] != 'Sin domar',
    'patron' => d.attributes['injertada'] == 'Sí',
    _ => true,
  };
}

/// Opciones válidas del atributo según lo demás (sexo «Mixto» en grupos, reproducción según el sexo).
List<String> attributeOptions(AttributeDef a, ListingDraft d, ProductType? t) {
  final base = a.type == AttributeDataType.boolean ? const ['Sí', 'No'] : a.options;
  if (a.key == 'sexo' || a.key == 'sexo_equino') {
    final group = isGroup(d, t);
    final opts = base.where((o) => o != 'Mixto').toList();
    return group ? [...opts, 'Mixto'] : opts;
  }
  if (a.key == 'estado_reproductivo') {
    final sex = _sex(d);
    if (sex == 'Macho') return base.where((o) => o == 'No aplica' || o == 'Semental activo').toList();
    if (sex == 'Hembra') return base.where((o) => o != 'Semental activo').toList();
  }
  return base;
}

/// Etiqueta según el contexto (promedios cuando hay varios animales; lote de producción en miel).
String attributeLabel(AttributeDef a, ListingDraft d, ProductType? t) {
  if (isAnimal(t) && isGroup(d, t) && (a.key == 'peso' || a.key.startsWith('edad_') || a.key == 'altura')) {
    return '${a.label} promedio';
  }
  if (a.key == 'lote') return 'Lote de producción (n.º)';
  return a.label;
}

/// Ficha final: lo visible que el vendedor llenó + lo que se respondió en «Lo básico».
/// Lo oculto se descarta (p. ej. «tratamientos» si después marcó «Sano»).
Map<String, String> attributesForApi(ListingDraft d, ProductType t) {
  final out = <String, String>{};
  for (final a in t.attributes) {
    final v = (d.attributes[a.key] ?? '').trim();
    if (v.isEmpty || !attributeVisible(a, d, t)) continue;
    // Una opción que ya no vale (p. ej. «Gestante» tras cambiar el sexo a Macho) no se manda.
    if (a.type == AttributeDataType.select && !attributeOptions(a, d, t).contains(v)) continue;
    out[a.key] = v;
  }
  out.addAll(answeredInBasics(d, t));
  return out;
}
