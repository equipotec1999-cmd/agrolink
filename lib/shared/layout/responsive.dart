import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Ancho desde el que la app usa el diseño de computadora (barra lateral, cuadrículas anchas,
/// detalle en dos columnas).
const kWideBreakpoint = 900.0;

/// Ancho máximo del contenido en pantallas muy grandes (más allá se centra).
const kMaxContentWidth = 1480.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideBreakpoint;

/// Margen lateral: 20 en el teléfono; en computadora crece para centrar el contenido.
double pagePadding(BuildContext context, {double max = kMaxContentWidth}) {
  final w = MediaQuery.sizeOf(context).width;
  if (w < kWideBreakpoint) return 20;
  return math.max(32, (w - max) / 2);
}

/// Cuadrícula de tarjetas de publicaciones: 2 columnas en el teléfono y tantas como
/// quepan en pantallas anchas.
SliverGridDelegate listingGridDelegate(BuildContext context) => SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: isWide(context) ? 270 : 240,
      mainAxisSpacing: isWide(context) ? 18 : 14,
      crossAxisSpacing: isWide(context) ? 18 : 14,
      childAspectRatio: 0.66,
    );

/// Pantallas de formulario o lectura (configuración, chat, editar...): en computadora quedan
/// en una columna legible al centro, con el fondo de la app a los lados.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 860});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width < kWideBreakpoint) return child;
    final w = math.min(maxWidth, size.width);
    return ColoredBox(
      color: AppColors.ink,
      child: Center(
        child: Container(
          width: w,
          decoration: const BoxDecoration(
            border: Border.symmetric(vertical: BorderSide(color: AppColors.line)),
          ),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: Size(w, size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
