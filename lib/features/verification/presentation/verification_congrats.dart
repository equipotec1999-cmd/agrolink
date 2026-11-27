import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../auth/application/auth_controller.dart';
import '../../notifications/application/notifications_controller.dart';
import '../data/verification_repository.dart';

/// Envuelve la app con sesión: cuando moderación aprueba la verificación, muestra una sola vez
/// el cuadro «¡Felicidades, ya eres un usuario verificado!».
class VerificationCongratsListener extends ConsumerStatefulWidget {
  const VerificationCongratsListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<VerificationCongratsListener> createState() => _VerificationCongratsListenerState();
}

class _VerificationCongratsListenerState extends ConsumerState<VerificationCongratsListener> {
  bool _shown = false;

  Future<void> _show() async {
    if (_shown) return;
    _shown = true;
    // Se marca vista antes de mostrarla: si la app se cierra con el cuadro abierto no se repite.
    try {
      await ref.read(verificationRepositoryProvider).markCongratsSeen();
    } catch (_) {}
    await ref.read(authProvider.notifier).refreshUser(); // la insignia en el perfil
    if (!mounted) return;
    await showVerifiedCongrats(context);
    ref.invalidate(verificationStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    // Llegó la notificación de aprobada (polling o push): se vuelve a pedir el estado.
    ref.listen<int>(
      notificationsProvider.select(
        (s) => s.items.where((n) => n.type == 'verification_approved' && !n.read).length,
      ),
      (prev, next) {
        if (next > (prev ?? 0)) ref.invalidate(verificationStatusProvider);
      },
    );
    ref.listen<AsyncValue<VerificationStatus>>(verificationStatusProvider, (_, next) {
      if (next.value?.congratsPending == true) _show();
    });
    return widget.child;
  }
}

Future<void> showVerifiedCongrats(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
              child: const Icon(Icons.verified_rounded, size: 50, color: AppColors.ink),
            ),
            const SizedBox(height: 18),
            const Text('¡Felicidades!', style: AppText.h2, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            const Text(
              'Ya eres un usuario verificado. Tu perfil y tus publicaciones muestran la insignia, '
              'y los compradores confían más en ti.',
              style: AppText.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            AgroButton(
              label: '¡Genial!',
              icon: Icons.celebration_rounded,
              tone: ButtonTone.lime,
              onTap: () => Navigator.of(dialog).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}
