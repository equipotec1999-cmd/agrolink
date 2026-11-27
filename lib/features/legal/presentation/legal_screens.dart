import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../../auth/application/auth_controller.dart';
import '../data/legal_repository.dart';
import 'markdown_view.dart';

/// Pantalla de lectura: /legal/privacidad o /legal/terminos.
class LegalDocScreen extends ConsumerWidget {
  const LegalDocScreen({super.key, required this.doc});
  final String doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(legalDocProvider(doc));
    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('No pudimos cargar el texto. $e', style: AppText.muted, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  AgroButton(
                    label: 'Reintentar',
                    tone: ButtonTone.light,
                    height: 44,
                    expand: false,
                    onTap: () => ref.invalidate(legalDocProvider(doc)),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: () => context.pop(), child: const Text('Volver')),
                ],
              ),
            ),
          ),
          data: (d) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Row(
                children: [
                  CircleIconButton(icon: Icons.arrow_back_rounded, background: AppColors.cream, onTap: () => context.pop()),
                  const SizedBox(width: 12),
                  Expanded(child: Text(d.title, style: AppText.h3)),
                ],
              ),
              const SizedBox(height: 16),
              MarkdownView(d.markdown),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liga de texto para abrir un documento legal.
class LegalLink extends StatelessWidget {
  const LegalLink({super.key, required this.label, required this.doc});
  final String label;
  final String doc;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => context.push('/legal/$doc'),
        child: Text(
          label,
          style: AppText.muted.copyWith(
            color: AppColors.lime,
            fontWeight: FontWeight.w700,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.lime,
          ),
        ),
      );
}

/// Bloquea la app hasta que la cuenta acepte la versión vigente (cuentas creadas antes
/// de que existieran los textos o tras un cambio importante).
class TermsGate extends ConsumerStatefulWidget {
  const TermsGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends ConsumerState<TermsGate> {
  bool _checked = false;
  bool _busy = false;

  Future<void> _accept(String version) async {
    setState(() => _busy = true);
    try {
      await ref.read(legalRepositoryProvider).accept(version);
      await ref.read(authProvider.notifier).refreshUser();
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
      // 409: el texto cambió mientras se leía; se vuelve a pedir.
      ref.invalidate(legalDocProvider('terminos'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    if (user == null || !user.mustAcceptTerms) return widget.child;

    final terms = ref.watch(legalDocProvider('terminos'));
    final version = terms.value?.version ?? user.termsCurrentVersion;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
          children: [
            const Center(child: CategoryGlyph(value: 'document', size: 56, color: AppColors.lime)),
            const SizedBox(height: 18),
            const Text('Actualizamos nuestras reglas', style: AppText.h2, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            const Text(
              'Para seguir usando AgroLink, lee y acepta el aviso de privacidad y los términos de uso. '
              'Explican qué datos guardamos, quién los ve, cómo funcionan la entrega con PIN, las disputas y las sanciones.',
              style: AppText.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            _DocTile(label: 'Aviso de privacidad', onTap: () => context.push('/legal/privacidad')),
            _DocTile(label: 'Términos y condiciones', onTap: () => context.push('/legal/terminos')),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _checked,
              onChanged: (v) => setState(() => _checked = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              activeColor: AppColors.forest,
              title: const Text('Soy mayor de 18 años y acepto el aviso de privacidad y los términos.', style: AppText.bodyText),
            ),
            const SizedBox(height: 12),
            AgroButton(
              label: 'Aceptar y continuar',
              loading: _busy,
              onTap: (!_checked || _busy || version == null) ? null : () => _accept(version),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
              child: const Text('Ahora no, cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const CategoryGlyph(value: 'document', size: 20, color: AppColors.leaf),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: AppText.bodyStrong)),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Eliminar la cuenta propia: explica qué pasa, pide la contraseña y confirma.
Future<void> showDeleteAccountSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(21))),
    builder: (_) => const _DeleteAccountSheet(),
  );
}

class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet();

  @override
  ConsumerState<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Eliminar tu cuenta?'),
        content: const Text('No se puede deshacer. Perderás tus publicaciones, mensajes y reputación.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sí, eliminar', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(legalRepositoryProvider).deleteAccount(_password.text);
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      // El servidor ya revocó el token: se limpia la sesión local.
      try {
        await ref.read(authProvider.notifier).logout();
      } catch (_) {}
      router.go('/login');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.errors?['password'] is List ? (e.errors!['password'] as List).first.toString() : e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Eliminar mi cuenta', style: AppText.h3),
            const SizedBox(height: 10),
            const Text(
              'Se borran tu nombre, correo, teléfono y foto, y se ocultan tus publicaciones. '
              'El historial de operaciones y reseñas se conserva sin tus datos de contacto. '
              'Necesitas no tener operaciones ni disputas abiertas.',
              style: AppText.muted,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: true,
              style: AppText.bodyStrong,
              decoration: InputDecoration(
                hintText: 'Tu contraseña',
                hintStyle: AppText.muted,
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: AppText.muted.copyWith(color: AppColors.danger)),
            ],
            const SizedBox(height: 16),
            AgroButton(
              label: 'Eliminar mi cuenta',
              icon: Icons.delete_forever_rounded,
              tone: ButtonTone.light,
              loading: _busy,
              onTap: _busy ? null : _delete,
            ),
          ],
        ),
      ),
    );
  }
}
