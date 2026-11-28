import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_text.dart';
import 'agro_widgets.dart';

/// Abre la descarga de un APK de Android.
Future<void> _download(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Descarga de la app para Android (solo tiene sentido en la web): la versión completa
/// (AgroLink) o la ligera (AgroLite, para celulares sencillos o con poca memoria).
class AndroidDownloadButton extends StatelessWidget {
  const AndroidDownloadButton({super.key, this.tone = ButtonTone.lime, this.compact = false});

  final ButtonTone tone;

  /// En la barra lateral: botones más bajos y sin la explicación.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AgroButton(
          label: compact ? 'App completa' : 'Descargar AgroLink (completa)',
          icon: Icons.android_rounded,
          tone: tone,
          height: compact ? 46 : 58,
          onTap: () => _download(Env.apkUrl),
        ),
        const SizedBox(height: 8),
        AgroButton(
          label: compact ? 'App ligera (Lite)' : 'Descargar AgroLite (ligera)',
          icon: Icons.bolt_rounded,
          tone: ButtonTone.light,
          height: compact ? 46 : 58,
          onTap: () => _download(Env.apkLiteUrl),
        ),
        if (!compact) ...[
          const SizedBox(height: 6),
          Text(
            'AgroLite pesa menos y va más fluida en celulares sencillos. Puedes tener las dos instaladas.',
            style: AppText.muted.copyWith(fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
