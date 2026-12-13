import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../widgets/agrolink_logo.dart';
import '../widgets/app_shell.dart';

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

/// Pantallas abiertas fuera de las pestañas (configuración, chat, ventas…). En computadora:
/// la barra lateral a la izquierda y el contenido centrado sobre el fondo de la app, para que
/// la web se vea como una página y no como un celular con franjas a los lados.
/// `nav: false` = sin barra (pantallas dentro de las pestañas, que ya la tienen).
/// `brand: true` = entrar / registrarse: panel de la marca a la izquierda y el formulario a la derecha.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 920, this.nav = true, this.brand = false});

  final Widget child;
  final double maxWidth;
  final bool nav;
  final bool brand;

  static const _tabs = ['/home', '/search', '/inbox', '/profile'];

  /// Pantallas que cuelgan de Perfil: la barra marca «Perfil» mientras estás en ellas.
  /// Favoritos, Notificaciones y Configuración NO van aquí: tienen su propio renglón en la
  /// barra y se marcan solas (si estuvieran, se verían dos apartados activos a la vez).
  static const _profileRoutes = [
    '/profile', '/sales', '/purchases', '/stats', '/security', '/verification',
    '/saved-searches', '/about', '/team', '/moderation', '/compliance-rules', '/operations',
  ];

  int _navIndex(BuildContext context) {
    try {
      final path = GoRouterState.of(context).uri.path;
      if (path.startsWith('/chat')) return 2;
      if (_profileRoutes.any(path.startsWith)) return 3;
    } catch (_) {}
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width < kWideBreakpoint) return child;
    if (brand) return _BrandLayout(child: child);

    final avail = size.width - (nav ? SideNav.width : 0);
    final w = math.min(maxWidth, avail);
    final content = ColoredBox(
      color: AppColors.cream,
      child: Center(
        child: SizedBox(
          width: w,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: Size(w, size.height)),
            child: child,
          ),
        ),
      ),
    );
    if (!nav) return content;
    return Material(
      color: AppColors.cream,
      child: Row(
        children: [
          SideNav(
            index: _navIndex(context),
            onSelect: (i) => context.go(_tabs[i]),
            onPublish: () => context.push('/create'),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}

/// Entrar / registrarse en computadora: la marca a la izquierda, el formulario a la derecha.
class _BrandLayout extends StatelessWidget {
  const _BrandLayout({required this.child});
  final Widget child;

  static const _light = Color(0xFFF2EEE6);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final formW = (size.width * 0.42).clamp(440.0, 600.0);
    Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: _light.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, color: _light, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(text, style: AppText.bodyStrong.copyWith(color: _light, fontSize: 15.5))),
            ],
          ),
        );
    return Material(
      color: AppColors.cream,
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1F3D2B), Color(0xFF12241A)],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(48),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AgroLinkMark(size: 150, color: _light),
                        const SizedBox(height: 22),
                        const AgroLinkWordmark(size: 42, color: _light),
                        const SizedBox(height: 12),
                        Text(
                          'El campo, conectado.',
                          style: AppText.h2.copyWith(color: const Color(0xFFC6D96F)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 36),
                        point(Icons.handshake_outlined, 'Compra y vende directo, sin intermediarios'),
                        point(Icons.verified_outlined, 'Vendedores verificados y entregas con PIN'),
                        point(Icons.grass_rounded, 'Animales, miel, cosechas, talabartería y equipo'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: formW,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: Size(formW, size.height)),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
