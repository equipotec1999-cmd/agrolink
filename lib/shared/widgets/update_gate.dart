import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';

/// Al abrir la app (solo Android), revisa si GitHub tiene una compilación más nueva y
/// muestra un aviso con botón para descargarla. Se revisa una vez por sesión.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  static bool _checked = false;

  @override
  void initState() {
    super.initState();
    if (!_checked && !kIsWeb && defaultTargetPlatform == TargetPlatform.android && Env.buildNumber > 0) {
      _checked = true;
      Future.delayed(const Duration(seconds: 2), _check);
    }
  }

  Future<void> _check() async {
    try {
      final res = await http.get(Uri.parse(Env.versionJsonUrl)).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final latest = (data['build'] as num?)?.toInt() ?? 0;
      if (latest <= Env.buildNumber || !mounted) return;
      final version = data['version']?.toString() ?? '';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.system_update_rounded, size: 40),
          title: const Text('¡Hay una nueva versión!'),
          content: Text(
            'Ya salió AgroLink${version.isEmpty ? '' : ' $version'} con mejoras y correcciones. '
            'Descárgala e instálala encima de la que tienes; no pierdes tu cuenta ni tus datos.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Más tarde')),
            FilledButton.icon(
              icon: const Icon(Icons.download_rounded),
              label: const Text('Descargar'),
              onPressed: () {
                Navigator.pop(ctx);
                launchUrl(Uri.parse(Env.apkUrl), mode: LaunchMode.externalApplication);
              },
            ),
          ],
        ),
      );
    } catch (_) {
      // Sin internet o sin archivo de versión: no se molesta al usuario.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
