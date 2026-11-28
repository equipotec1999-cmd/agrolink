import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import 'agro_widgets.dart';

/// Abre la descarga del APK de Android.
Future<void> downloadAndroidApk() => launchUrl(Uri.parse(Env.apkUrl), mode: LaunchMode.externalApplication);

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
