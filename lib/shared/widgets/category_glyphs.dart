import 'package:flutter/material.dart';

/// Símbolos oficiales de la marca para las categorías y tipos de producto del
/// catálogo (PNG blanco con transparencia en assets/brand/glyphs/; se tiñen en
/// código al color que toque). Sustituyen a los emojis de colores.
///
/// La clave es el `icono` que manda el backend. 'bee' (que usan la categoría
/// Apicultura y el tipo Núcleos) se muestra como panal; 'crown' (Abeja reina)
/// como la abeja con corona.
const _glyphAssets = {
  'cow': 'cow', 'horse': 'horse', 'sheep': 'sheep', 'goat': 'goat', 'pig': 'pig', // animales
  'hive': 'hive', 'bee': 'comb', 'crown': 'crown', 'honey': 'honey', // apicultura
  'chili': 'chili', 'fruit': 'fruit', 'leaf': 'leaf', 'sprout': 'sprout', // agricultura
  // Talabartería y equipo (set de la marca, nov. 2026).
  'saddle': 'saddle', 'bridle': 'bridle', 'boot': 'boot', 'hat': 'hat', 'belt': 'belt', 'shirt': 'shirt',
  'tools': 'tools', 'fence': 'fence', 'tractor': 'tractor', 'beehive': 'beehive', 'misc': 'misc',
  // Símbolos de interfaz (avisos cortos).
  'warning': 'warning', 'done': 'done', 'sent': 'sent', 'copied': 'copied',
  'saved': 'saved', 'timeout': 'timeout', 'unlocked': 'unlocked', 'soon': 'soon',
  // Notificaciones, operaciones y avisos (set de la marca, nov. 2026).
  'chat': 'chat', 'offer': 'offer', 'deal': 'deal', 'package': 'package', 'star': 'star',
  'rejected': 'rejected', 'shield': 'shield', 'banned': 'banned', 'bell': 'bell',
  'buy': 'buy', 'sell': 'sell', 'flag': 'flag', 'lock': 'lock', 'pin': 'pin',
  'location': 'location', 'document': 'document', 'note': 'note', 'idea': 'idea',
  'truck': 'truck', 'payment': 'payment', 'cancel': 'cancel', 'delivered': 'delivered',
};

/// Emoji que se usaban en la app -> símbolo de la marca que los reemplaza (sin el selector
/// de variación U+FE0F, que algunos emoji traen y otros no). Los que no estén aquí se
/// siguen mostrando tal cual.
const _emojiToGlyph = {
  '⚠': 'warning', '✅': 'done', '📬': 'sent', '📋': 'copied',
  '🔖': 'saved', '⏱': 'timeout', '🔓': 'unlocked', '🚧': 'soon',
  '💬': 'chat', '🏷': 'offer', '🤝': 'deal', '📦': 'package', '⭐': 'star',
  '🚫': 'rejected', '🛡': 'shield', '⛔': 'banned', '🔔': 'bell',
  '🛒': 'buy', '🌾': 'sell', '🚩': 'flag', '🔒': 'lock', '🔐': 'lock', '🔢': 'pin',
  '📍': 'location', '📄': 'document', '📝': 'note', '💡': 'idea', '💾': 'saved',
  '🚚': 'truck', '💳': 'payment', '❌': 'cancel', '🌱': 'sprout',
};

/// Herramientas y equipo: se dibujan con íconos de Material (no hay símbolo de la marca aún).
const _materialGlyphs = <String, IconData>{
};

/// Clave de símbolo para un emoji, o el mismo valor si no tiene reemplazo.
String glyphKeyForEmoji(String emoji) => _emojiToGlyph[emoji.replaceAll('\uFE0F', '')] ?? emoji;

bool isGlyphKey(String value) => _glyphAssets.containsKey(value) || _materialGlyphs.containsKey(value);

/// Clave de ícono que manda el backend pero esta versión de la app aún no conoce
/// (p.ej. una categoría nueva): se dibuja un ícono genérico, nunca la palabra en inglés.
bool _isUnknownKey(String value) => RegExp(r'^[a-z][a-z_]*$').hasMatch(value) && !isGlyphKey(value);

/// ¿Se dibuja con un símbolo de la marca? (clave directa o emoji con reemplazo).
bool hasGlyph(String value) => isGlyphKey(value) || isGlyphKey(glyphKeyForEmoji(value)) || _isUnknownKey(value);

/// Si `value` es una clave reconocida, dibuja el símbolo de la marca. Si no,
/// se asume que ya es un emoji suelto (adornos de UI que no vienen del
/// catálogo, p.ej. una etiqueta de chip) y se muestra tal cual como texto —
/// así `AgroChip`/`ProductArt` sirven para ambos casos sin cambiar sus llamadas.
class CategoryGlyph extends StatelessWidget {
  const CategoryGlyph({super.key, required this.value, this.size = 32, this.color = Colors.white});

  final String value;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final key = isGlyphKey(value) ? value : glyphKeyForEmoji(value);
    if (_isUnknownKey(value)) return Icon(Icons.inventory_2_rounded, size: size * 0.9, color: color);
    if (!isGlyphKey(key)) {
      return Text(value, style: TextStyle(fontSize: size, height: 1));
    }
    final icon = _materialGlyphs[key];
    if (icon != null) return Icon(icon, size: size, color: color);
    return Image.asset(
      'assets/brand/glyphs/${_glyphAssets[key]}.png',
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stack) => SizedBox(width: size, height: size),
    );
  }
}

/// Emblema ilustrado de una categoría RAÍZ (Animales / Apicultura / Agricultura),
/// del set oficial de la marca. Solo para tamaños grandes (tarjetas de categoría):
/// a tamaño chip el detalle se pierde, ahí se sigue usando [CategoryGlyph].
///
/// Se busca por el id de la categoría (no por su clave de ícono) porque las claves
/// 'cow'/'bee'/'chili' también las usan tipos de producto individuales.
const _emblemAssets = {
  'animales': 'assets/brand/emblem_animales.png',
  'apicultura': 'assets/brand/emblem_apicultura.png',
  'agricultura': 'assets/brand/emblem_agricultura.png',
  'talabarteria': 'assets/brand/emblem_talabarteria.png',
};

bool hasCategoryEmblem(String categoryId) => _emblemAssets.containsKey(categoryId);

class CategoryEmblem extends StatelessWidget {
  const CategoryEmblem({super.key, required this.categoryId, this.height = 80, this.color = Colors.white});

  final String categoryId;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final asset = _emblemAssets[categoryId];
    if (asset == null) return SizedBox(height: height);
    return Image.asset(
      asset,
      height: height,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stack) => SizedBox(height: height),
    );
  }
}
