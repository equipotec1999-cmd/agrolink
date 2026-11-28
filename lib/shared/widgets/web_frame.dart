import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'agro_widgets.dart';
import 'agrolink_logo.dart';

/// Abre la descarga del APK de Android.
Future<void> downloadAndroidApk() => launchUrl(Uri.parse(Env.apkUrl), mode: LaunchMode.externalApplication);

/// En la web, con pantalla ancha: la app queda en una columna al centro-derecha y a la
/// izquierda va la presentación con el botón para descargar el APK. En teléfono no hace nada.
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.child});

  final Widget child;

  static const appWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return child;
    final width = MediaQuery.sizeOf(context).width;
    if (width < 760) return child;

    final app = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: appWidth,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(size: Size(appWidth, MediaQuery.sizeOf(context).height - 32)),
          child: child,
        ),
      ),
    );

    return ColoredBox(
      color: AppColors.ink,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            if (width >= 1040)
              const Expanded(child: _WebPresentation())
            else
              const SizedBox(width: 16),
            Center(child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line, width: 1.2),
              ),
              child: app,
            )),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }
}

class _WebPresentation extends StatelessWidget {
  const _WebPresentation();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AgroLinkMark(size: 96),
                const SizedBox(height: 18),
                const AgroLinkWordmark(size: 30),
                const SizedBox(height: 14),
                Text(
                  'El mercado del campo. Compra, vende y negocia animales, miel y cosechas en México.',
                  style: AppText.bodyText.copyWith(color: AppColors.bone, fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 28),
                const AndroidDownloadButton(),
                const SizedBox(height: 10),
                Text(
                  'Usa AgroLink aquí en tu computadora o instala la app en tu celular Android.',
                  style: AppText.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón «Descargar para Android» (solo tiene sentido en la web).
class AndroidDownloadButton extends StatelessWidget {
  const AndroidDownloadButton({super.key, this.tone = ButtonTone.lime});

  final ButtonTone tone;

  @override
  Widget build(BuildContext context) {
    return AgroButton(
      label: 'Descargar app para Android',
      icon: Icons.android_rounded,
      tone: tone,
      onTap: downloadAndroidApk,
    );
  }
}
