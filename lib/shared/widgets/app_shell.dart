import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../features/chat/application/chat_controller.dart';
import '../../features/legal/presentation/legal_screens.dart';
import '../../features/my_listings/data/my_listings_repository.dart';
import '../../features/settings/data/account_repository.dart';
import '../../features/team/presentation/moderator_invite_listener.dart';
import '../../features/verification/presentation/verification_congrats.dart';
import '../layout/responsive.dart';
import 'agro_widgets.dart';
import 'agrolink_logo.dart';
import 'motion.dart';
import 'app_tour.dart';
import 'update_gate.dart';
import 'web_frame.dart';

/// Contenedor con barra de navegación flotante y botón central "Publicar".
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    // Si la cuenta no ha aceptado la versión vigente de los textos legales, se pide antes de todo.
    void select(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);
    final size = MediaQuery.sizeOf(context);

    // Computadora / pantalla ancha: barra lateral fija y el contenido ocupa el resto.
    final Widget body;
    if (size.width >= kWideBreakpoint) {
      body = Scaffold(
        body: Row(
          children: [
            SideNav(index: shell.currentIndex, onSelect: select, onPublish: () => context.push('/create'), withTourKeys: true),
            Expanded(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: Size(size.width - SideNav.width, size.height)),
                child: shell,
              ),
            ),
          ],
        ),
      );
    } else {
      body = Scaffold(
        extendBody: true,
        body: shell,
        bottomNavigationBar: _AgroNavBar(
          index: shell.currentIndex,
          onSelect: select,
          onPublish: () => context.push('/create'),
        ),
      );
    }

    return TermsGate(
      child: UpdateGate(child: ModeratorInviteListener(child: VerificationCongratsListener(child: body))),
    );
  }
}

class _AgroNavBar extends ConsumerWidget {
  const _AgroNavBar({required this.index, required this.onSelect, required this.onPublish});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onPublish;

  static const _items = [
    (Icons.home_outlined, 'Inicio'),
    (Icons.search_rounded, 'Buscar'),
    (Icons.chat_bubble_outline_rounded, 'Mensajes'),
    (Icons.person_outline_rounded, 'Perfil'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);

    Widget item(int i) {
      final (icon, label) = _items[i];
      final active = i == index;
      return Expanded(
        key: i == 2 ? TourKeys.messages : (i == 3 ? TourKeys.profile : null),
        child: Pressable(
          scale: 0.9,
          onTap: () {
            // Al entrar a Perfil se vuelven a pedir sus cifras y sus publicaciones (pudieron cambiar).
            if (i == 3) {
              ref.invalidate(profileStatsProvider);
              ref.invalidate(myListingsProvider);
            }
            onSelect(i);
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Icon(
                      icon,
                      size: 23,
                      color: active ? AppColors.lime : AppColors.bone.withValues(alpha: 0.45),
                    ),
                  ),
                  if (i == 2 && unread > 0)
                    Positioned(
                      right: -2,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.clay,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.ink, width: 1.5),
                        ),
                        child: Text(
                          '$unread',
                          style: AppText.label.copyWith(color: Colors.white, fontSize: 10),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: AppText.label.copyWith(
                  fontSize: 10.5,
                  color: active ? AppColors.bone : AppColors.bone.withValues(alpha: 0.45),
                ),
                child: Text(label),
              ),
              const SizedBox(height: 4),
              // Rombito bajo la pestaña activa (motivo ◇ del logo).
              AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: active ? 1 : 0,
                child: Transform.rotate(
                  angle: 0.785398,
                  child: Container(width: 5, height: 5, color: AppColors.lime),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(20),
            // Sombra corta y tenue: solo separa la barra del contenido que pasa por debajo.
            boxShadow: [
              BoxShadow(color: AppColors.ink.withValues(alpha: 0.18), blurRadius: 12, offset: const Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              item(0),
              item(1),
              _PublishButton(key: TourKeys.publish, onTap: onPublish),
              item(2),
              item(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _PublishButton extends StatelessWidget {
  const _PublishButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Pressable(
        scale: 0.88,
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: AppColors.bone,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.add_rounded, color: AppColors.ink, size: 30),
        ),
      ),
    );
  }
}

/// Pantallas de la barra lateral que no son pestañas: entre ellas se reemplaza en vez de apilar.
const _extras = {'/favorites', '/notifications', '/settings'};

/// Barra lateral para computadora: logo, Publicar, secciones y accesos rápidos.
/// Barra lateral de computadora. También la usan las pantallas abiertas fuera de las pestañas
/// (ajustes, ventas, chat…) para que en la web no parezcan una app de celular.
class SideNav extends ConsumerWidget {
  const SideNav({
    super.key,
    required this.index,
    required this.onSelect,
    required this.onPublish,
    this.withTourKeys = false,
  });

  static const width = 252.0;

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onPublish;

  /// Solo la barra de las pestañas lleva las llaves del recorrido (no pueden repetirse).
  final bool withTourKeys;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);

    // Ruta actual: con esto se marca el apartado en el que ya estás y, sobre todo, no se
    // vuelve a apilar la misma pantalla al tocarlo otra vez (eso era lo que en la web
    // parecía que la página se reiniciaba a cada rato).
    String path;
    try {
      path = GoRouterState.of(context).uri.path;
    } catch (_) {
      path = '';
    }

    /// Abre una pantalla de fuera de las pestañas. Si ya estás en ella, no hace nada.
    void open(String route) {
      if (path == route) return;
      // Reemplaza en vez de apilar cuando se salta entre estas pantallas: así «atrás»
      // regresa a la pestaña y no a la pantalla anterior de la barra.
      if (_extras.contains(path)) {
        context.pushReplacement(route);
      } else {
        context.push(route);
      }
    }

    Widget item({
      Key? key,
      required IconData icon,
      required String label,
      required bool active,
      required VoidCallback onTap,
      int badge = 0,
    }) {
      return Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? AppColors.forest.withValues(alpha: 0.28) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: active ? AppColors.lime : AppColors.bone.withValues(alpha: 0.6)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: AppText.bodyStrong.copyWith(
                        color: active ? AppColors.bone : AppColors.bone.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  if (badge > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.clay, borderRadius: BorderRadius.circular(8)),
                      child: Text('$badge', style: AppText.label.copyWith(color: Colors.white, fontSize: 11)),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    void go(int i) {
      if (i == 3) {
        ref.invalidate(profileStatsProvider);
        ref.invalidate(myListingsProvider);
      }
      onSelect(i);
    }

    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: AppColors.ink,
        border: Border(right: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        // En monitores bajitos la barra se desplaza en vez de desbordarse.
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: const [
                  AgroLinkMark(size: 40),
                  SizedBox(width: 10),
                  Flexible(child: AgroLinkWordmark(size: 20)),
                ],
              ),
              const SizedBox(height: 28),
              AgroButton(key: withTourKeys ? TourKeys.publish : null, label: 'Publicar', icon: Icons.add_rounded, tone: ButtonTone.lime, height: 50, onTap: onPublish),
              const SizedBox(height: 22),
              item(icon: Icons.home_outlined, label: 'Inicio', active: index == 0, onTap: () => go(0)),
              item(icon: Icons.search_rounded, label: 'Buscar', active: index == 1, onTap: () => go(1)),
              item(
                key: withTourKeys ? TourKeys.messages : null,
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Mensajes',
                active: index == 2,
                badge: unread,
                onTap: () => go(2),
              ),
              item(key: withTourKeys ? TourKeys.profile : null, icon: Icons.person_outline_rounded, label: 'Perfil', active: index == 3, onTap: () => go(3)),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(color: AppColors.line, height: 1),
              ),
              item(
                icon: Icons.favorite_border_rounded,
                label: 'Favoritos',
                active: path == '/favorites',
                onTap: () => open('/favorites'),
              ),
              item(
                icon: Icons.notifications_none_rounded,
                label: 'Notificaciones',
                active: path == '/notifications',
                onTap: () => open('/notifications'),
              ),
              item(
                icon: Icons.settings_outlined,
                label: 'Configuración',
                active: path == '/settings',
                onTap: () => open('/settings'),
              ),
              const Spacer(),
              if (kIsWeb) ...[
                Text('Descarga para Android', style: AppText.label.copyWith(color: AppColors.bone.withValues(alpha: 0.6))),
                const SizedBox(height: 8),
                const AndroidDownloadButton(compact: true),
              ],
            ],
          ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
