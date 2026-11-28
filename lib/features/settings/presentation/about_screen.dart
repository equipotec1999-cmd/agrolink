import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/agrolink_logo.dart';
import '../../../shared/widgets/web_frame.dart';
import '../domain/app_releases.dart';

/// Acerca de AgroLink: versión actual e historial de versiones.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(
              children: [
                CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                const SizedBox(width: 12),
                const Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('Acerca de', style: AppText.h1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Center(child: AgroLinkMark(size: 72)),
            const SizedBox(height: 10),
            const Center(child: AgroLinkWordmark(size: 24)),
            const SizedBox(height: 6),
            Center(child: Text('El mercado del campo · versión $currentAppVersion', style: AppText.muted)),
            const SizedBox(height: 6),
            const Center(
              child: Text(
                'Compra, vende y negocia productos del campo en México.',
                style: AppText.bodyText,
                textAlign: TextAlign.center,
              ),
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 18),
              const AndroidDownloadButton(),
            ],
            const SizedBox(height: 24),
            const Text('Historial de versiones', style: AppText.h3),
            const SizedBox(height: 10),
            for (var i = 0; i < appReleases.length; i++) _ReleaseCard(release: appReleases[i], current: i == 0),
          ],
        ),
      ),
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.release, required this.current});

  final AppRelease release;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: current ? AppColors.forest : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('v${release.version}', style: AppText.title),
              const SizedBox(width: 8),
              if (current)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.forest, borderRadius: BorderRadius.circular(20)),
                  child: const Text('Actual', style: TextStyle(color: AppColors.bone, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              const Spacer(),
              Text(release.date, style: AppText.muted),
            ],
          ),
          const SizedBox(height: 2),
          Text(release.title, style: AppText.bodyStrong),
          const SizedBox(height: 8),
          for (final c in release.changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 8),
                    child: CircleAvatar(radius: 2.5, backgroundColor: AppColors.leaf),
                  ),
                  Expanded(child: Text(c, style: AppText.bodyText)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
