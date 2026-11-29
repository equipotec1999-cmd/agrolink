import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../notifications/application/notifications_controller.dart';
import '../data/team_repository.dart';

/// Cuando el dueño de AgroLink invita a esta cuenta a moderación, sale un aviso en pantalla
/// para aceptar (y ver el PIN) o rechazar. Se revisa al abrir la app, al volver a ella y cuando
/// llega la notificación de la invitación.
class ModeratorInviteListener extends ConsumerStatefulWidget {
  const ModeratorInviteListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<ModeratorInviteListener> createState() => _ModeratorInviteListenerState();
}

class _ModeratorInviteListenerState extends ConsumerState<ModeratorInviteListener> with WidgetsBindingObserver {
  bool _open = false;
  bool _later = false; // «Más tarde»: no se vuelve a mostrar en esta sesión.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual<AsyncValue<MyInvitation>>(myModeratorInvitationProvider, (_, next) {
      final inv = next.value;
      // Si ya aceptó (tiene PIN), no se insiste: entra desde Configuración.
      if (inv != null && inv.invited && !inv.accepted) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _show());
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(myModeratorInvitationProvider);
  }

  Future<void> _show() async {
    if (_open || _later || !mounted) return;
    _open = true;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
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
                child: const Icon(Icons.shield_rounded, size: 46, color: AppColors.ink),
              ),
              const SizedBox(height: 18),
              const Text('Te invitaron a moderación', style: AppText.h2, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'El dueño de AgroLink quiere que formes parte del equipo de moderación. '
                'Si aceptas, te saldrá un PIN de 6 dígitos que le tienes que dictar.',
                style: AppText.muted,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AgroButton(
                label: 'Aceptar y ver mi PIN',
                icon: Icons.check_rounded,
                tone: ButtonTone.lime,
                onTap: () => Navigator.of(dialog).pop('accept'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextButton(onPressed: () => Navigator.of(dialog).pop('later'), child: const Text('Más tarde'))),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(dialog).pop('decline'),
                      child: const Text('Rechazar', style: TextStyle(color: AppColors.danger)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _open = false;
    if (!mounted) return;
    switch (choice) {
      case 'accept':
        context.push('/team/join');
      case 'decline':
        try {
          await ref.read(teamRepositoryProvider).declineInvitation();
        } catch (_) {}
        ref.invalidate(myModeratorInvitationProvider);
        if (mounted) showAgroSnack(context, 'Rechazaste la invitación', emoji: '✅');
      default:
        _later = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Llegó la notificación de la invitación (polling o push): se vuelve a preguntar.
    ref.listen<int>(
      notificationsProvider.select((s) => s.items.where((n) => n.type == 'moderator_invited' && !n.read).length),
      (prev, next) {
        if (next > (prev ?? 0)) {
          _later = false;
          ref.invalidate(myModeratorInvitationProvider);
        }
      },
    );
    return widget.child;
  }
}
