import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'app_tour.dart';

/// Señala el texto de la ubicación (arriba a la izquierda del inicio) con un pulso y un globo
/// «Activa tu ubicación» mientras no esté activa. Se muestra cada vez que se abre la app hasta
/// que el usuario la active; con la X se oculta por esta sesión.
class LocationCoach extends StatefulWidget {
  const LocationCoach({super.key, required this.show, required this.onActivate, required this.child});

  final bool show;
  final VoidCallback onActivate;
  final Widget child;

  @override
  State<LocationCoach> createState() => _LocationCoachState();
}

class _LocationCoachState extends State<LocationCoach> with SingleTickerProviderStateMixin {
  static bool _dismissed = false; // por sesión

  final _link = LayerLink();
  final _portal = OverlayPortalController();
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  // Espera a que termine el recorrido de bienvenida para no encimarse.
  bool get _visible => widget.show && !_dismissed && !AppTour.active.value;

  @override
  void initState() {
    super.initState();
    AppTour.active.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(LocationCoach old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    // Un momento después de abrir, para que no salga encima de la animación de entrada.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (mounted) setState(() {});
      if (_visible) {
        await Future.delayed(const Duration(milliseconds: 1400));
        if (mounted && _visible && !_portal.isShowing) _portal.show();
      } else if (_portal.isShowing) {
        _portal.hide();
      }
    });
  }

  @override
  void dispose() {
    AppTour.active.removeListener(_sync);
    _pulse.dispose();
    super.dispose();
  }

  void _close() {
    _dismissed = true;
    _portal.hide();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final target = CompositedTransformTarget(
      link: _link,
      child: _visible
          ? AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final t = Curves.easeOut.transform(_pulse.value);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.honey.withValues(alpha: 0.55 * (1 - t)),
                        blurRadius: 4 + 10 * t,
                        spreadRadius: 1 + 5 * t,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: widget.child,
            )
          : widget.child,
    );

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => Positioned(
        width: 270,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(-6, 8),
          child: _Bubble(
            onActivate: () {
              _close();
              widget.onActivate();
            },
            onClose: _close,
          ),
        ),
      ),
      child: target,
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.onActivate, required this.onClose});
  final VoidCallback onActivate;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Flechita que apunta a la ubicación.
          Padding(
            padding: const EdgeInsets.only(left: 18),
            child: CustomPaint(size: const Size(18, 9), painter: _ArrowPainter(AppColors.honey)),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              color: AppColors.honey,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 6))],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.location_on_rounded, color: AppColors.ink, size: 22),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Activa tu ubicación', style: AppText.bodyStrong.copyWith(color: AppColors.ink)),
                      const SizedBox(height: 2),
                      Text(
                        'Así ves primero lo que se vende cerca de ti y a cuántos km está.',
                        style: AppText.muted.copyWith(color: AppColors.ink, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: onActivate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(10)),
                          child: const Text(
                            'Activar ahora',
                            style: TextStyle(color: AppColors.honey, fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Cerrar',
                  icon: const Icon(Icons.close_rounded, color: AppColors.ink, size: 20),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
}
