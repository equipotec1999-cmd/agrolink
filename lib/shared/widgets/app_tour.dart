import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';

/// Lo que señala el recorrido de bienvenida. Cada widget señalado se envuelve con su llave.
class TourKeys {
  static final search = GlobalKey(debugLabel: 'tour-search');
  static final categories = GlobalKey(debugLabel: 'tour-categories');
  static final bell = GlobalKey(debugLabel: 'tour-bell');
  static final publish = GlobalKey(debugLabel: 'tour-publish');
  static final messages = GlobalKey(debugLabel: 'tour-messages');
  static final profile = GlobalKey(debugLabel: 'tour-profile');
}

class _Step {
  const _Step(this.key, this.title, this.text);
  final GlobalKey key;
  final String title;
  final String text;
}

/// Recorrido corto la primera vez que se abre la app: un cuadrito por cada parte importante,
/// con una frase. Se toca en cualquier lado para avanzar y se puede saltar.
class AppTour {
  /// true mientras el recorrido está pendiente o en pantalla (otros avisos esperan).
  static final active = ValueNotifier<bool>(false);

  static const _storageKey = 'agrolink_tour_v1';
  static bool _checked = false;

  static final _steps = [
    _Step(TourKeys.search, 'Busca', 'Encuentra animales, miel, cosechas o vendedores.'),
    _Step(TourKeys.categories, 'Categorías', 'Explora cada sección del campo.'),
    _Step(TourKeys.bell, 'Avisos', 'Ofertas, mensajes y ventas al momento.'),
    _Step(TourKeys.publish, 'Publica', 'Vende lo tuyo en unos minutos.'),
    _Step(TourKeys.messages, 'Mensajes', 'Platica y negocia con ofertas.'),
    _Step(TourKeys.profile, 'Tu perfil', 'Tus publicaciones, ventas y ajustes.'),
  ];

  /// Lo muestra una sola vez por dispositivo.
  static Future<void> maybeStart(BuildContext context) async {
    if (_checked) return;
    _checked = true;
    const storage = FlutterSecureStorage();
    try {
      if (await storage.read(key: _storageKey) != null) return;
    } catch (_) {
      return;
    }
    active.value = true;
    try {
      await storage.write(key: _storageKey, value: '1');
    } catch (_) {}
    // Deja que el inicio termine de dibujarse antes de señalar.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!context.mounted) {
      active.value = false;
      return;
    }
    final steps = _steps.where((s) => s.key.currentContext != null).toList();
    if (steps.isEmpty) {
      active.value = false;
      return;
    }
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _TourOverlay(
        steps: steps,
        onDone: () {
          entry.remove();
          active.value = false;
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.steps, required this.onDone});
  final List<_Step> steps;
  final VoidCallback onDone;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int _i = 0;

  void _next() {
    if (_i >= widget.steps.length - 1) return widget.onDone();
    setState(() => _i++);
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return (box.localToGlobal(Offset.zero) & box.size).inflate(6);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_i];
    final size = MediaQuery.sizeOf(context);
    final rect = _rectOf(step.key);
    if (rect == null) {
      // Lo señalado ya no está en pantalla: se pasa al siguiente.
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _next() : null);
      return const SizedBox.shrink();
    }
    final bubbleW = (size.width - 32).clamp(0.0, 280.0);
    final left = (rect.center.dx - bubbleW / 2).clamp(16.0, size.width - 16 - bubbleW);
    final below = rect.center.dy < size.height / 2;
    final last = _i == widget.steps.length - 1;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _next,
              child: TweenAnimationBuilder<Rect?>(
                tween: RectTween(end: rect),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                builder: (context, r, _) => CustomPaint(painter: _HolePainter(r ?? rect)),
              ),
            ),
          ),
          Positioned(
            left: left,
            width: bubbleW,
            top: below ? rect.bottom + 12 : null,
            bottom: below ? null : size.height - rect.top + 12,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_i),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 220),
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(offset: Offset(0, (below ? -6 : 6) * (1 - t)), child: child),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.lime, width: 1.4),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 6))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(step.title, style: AppText.bodyStrong),
                    const SizedBox(height: 2),
                    Text(step.text, style: AppText.muted.copyWith(fontSize: 13)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text('${_i + 1} de ${widget.steps.length}', style: AppText.muted.copyWith(fontSize: 11.5)),
                        const Spacer(),
                        if (!last) TextButton(onPressed: widget.onDone, child: const Text('Saltar')),
                        TextButton(onPressed: _next, child: Text(last ? 'Listo' : 'Siguiente')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Oscurece la pantalla dejando un hueco con borde alrededor de lo señalado.
class _HolePainter extends CustomPainter {
  _HolePainter(this.rect);
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    final path = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(hole),
    );
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.5));
    canvas.drawRRect(
      hole,
      Paint()
        ..color = AppColors.lime
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.rect != rect;
}
