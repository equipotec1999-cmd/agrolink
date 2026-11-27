import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../data/team_repository.dart';

/// Equipo de moderación (solo la cuenta dueña): lista, agregar con correo + código y quitar.
class ModeratorsScreen extends ConsumerWidget {
  const ModeratorsScreen({super.key});

  Future<void> _remove(BuildContext context, WidgetRef ref, TeamMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Quitar del equipo?'),
        content: Text('${m.name} (${m.email}) dejará de ser moderador y se cerrarán sus sesiones.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Quitar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(teamRepositoryProvider).remove(m.id);
      ref.invalidate(moderatorsProvider);
      if (context.mounted) showAgroSnack(context, 'Se quitó a ${m.name}', emoji: '✅');
    } on ApiException catch (e) {
      if (context.mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = ref.watch(moderatorsProvider);
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(moderatorsProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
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
                      child: Text('Moderadores', style: AppText.h1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Solo tú ves esta lista y puedes agregar o quitar moderadores.', style: AppText.muted),
              const SizedBox(height: 16),
              AgroButton(
                label: 'Agregar moderador',
                icon: Icons.person_add_alt_1_rounded,
                tone: ButtonTone.lime,
                onTap: () async {
                  final added = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: AppColors.surface,
                    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                    builder: (_) => const _AddModeratorSheet(),
                  );
                  if (added == true) ref.invalidate(moderatorsProvider);
                },
              ),
              const SizedBox(height: 18),
              team.when(
                loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
                error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
                data: (list) => Column(
                  children: [
                    for (final m in list)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.line, width: 1.2),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: AppColors.lime,
                              child: Text(
                                m.name.isEmpty ? '?' : m.name[0].toUpperCase(),
                                style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(m.email, style: AppText.muted.copyWith(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 4),
                                  Wrap(spacing: 6, runSpacing: 4, children: [
                                    StatusPill(label: m.roleLabel, color: m.isOwner ? AppColors.honey : AppColors.success),
                                    if (!m.twoFactorEnabled)
                                      const StatusPill(label: 'Sin verificación en dos pasos', color: AppColors.danger),
                                  ]),
                                ],
                              ),
                            ),
                            if (!m.isOwner)
                              IconButton(
                                tooltip: 'Quitar',
                                icon: const Icon(Icons.person_remove_outlined, color: AppColors.danger),
                                onPressed: () => _remove(context, ref, m),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddModeratorSheet extends ConsumerStatefulWidget {
  const _AddModeratorSheet();

  @override
  ConsumerState<_AddModeratorSheet> createState() => _AddModeratorSheetState();
}

class _AddModeratorSheetState extends ConsumerState<_AddModeratorSheet> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_email.text.contains('@')) return showAgroSnack(context, 'Escribe su correo', emoji: '⚠️');
    if (_code.text.trim().length != 6) return showAgroSnack(context, 'El código tiene 6 dígitos', emoji: '⚠️');
    setState(() => _busy = true);
    try {
      await ref.read(teamRepositoryProvider).add(_email.text, _code.text);
      if (!mounted) return;
      showAgroSnack(context, 'Moderador agregado', emoji: '🛡️');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 18, 22, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Agregar moderador', style: AppText.h2),
          const SizedBox(height: 6),
          const Text(
            'Pídele que abra AgroLink › Configuración › «Unirme a moderación». Le saldrá un código de 6 dígitos: '
            'escribe aquí su correo y ese código.',
            style: AppText.muted,
          ),
          const SizedBox(height: 16),
          AgroTextField(label: 'Correo de la persona', controller: _email, keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 12),
          AgroTextField(
            label: 'Código de su pantalla',
            controller: _code,
            keyboardType: TextInputType.number,
            hint: '______',
          ),
          const SizedBox(height: 18),
          AgroButton(label: 'Agregar', icon: Icons.check_rounded, tone: ButtonTone.lime, loading: _busy, onTap: _submit),
        ],
      ),
    );
  }
}

/// Pantalla de quien quiere ser moderador: muestra su código (vence en 10 min) para dictárselo a la dueña.
class ModeratorInviteScreen extends ConsumerStatefulWidget {
  const ModeratorInviteScreen({super.key});

  @override
  ConsumerState<ModeratorInviteScreen> createState() => _ModeratorInviteScreenState();
}

class _ModeratorInviteScreenState extends ConsumerState<ModeratorInviteScreen> {
  InviteCode? _invite;
  String? _error;
  bool _loading = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _generate();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final i = await ref.read(teamRepositoryProvider).inviteCode();
      if (mounted) setState(() => _invite = i);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = _invite;
    final left = invite?.expiresAt.difference(DateTime.now());
    final expired = left != null && left.isNegative;
    String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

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
                    child: Text('Unirme a moderación', style: AppText.h1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Dale este código a quien administra AgroLink junto con tu correo. Solo esa persona puede agregarte.',
              style: AppText.muted,
            ),
            const SizedBox(height: 24),
            if (_error != null)
              EmptyState(icon: Icons.info_outline_rounded, title: 'No se pudo generar', message: _error!)
            else if (invite == null || _loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
                decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    const Text('TU CÓDIGO',
                        style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w700, color: AppColors.ink)),
                    const SizedBox(height: 8),
                    FittedBox(
                      child: Text(
                        expired ? '— — —' : '${invite.code.substring(0, 3)} ${invite.code.substring(3)}',
                        style: const TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 6,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      expired ? 'El código venció' : 'Vence en ${mmss(left!)}',
                      style: const TextStyle(fontSize: 13, color: AppColors.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(invite.email, style: const TextStyle(fontSize: 13, color: AppColors.ink)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!expired)
                AgroButton(
                  label: 'Copiar código',
                  icon: Icons.copy_rounded,
                  tone: ButtonTone.light,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: invite.code));
                    showAgroSnack(context, 'Código copiado', emoji: '📋');
                  },
                ),
              const SizedBox(height: 8),
              AgroButton(label: 'Generar otro', icon: Icons.refresh_rounded, tone: ButtonTone.light, onTap: _generate),
            ],
          ],
        ),
      ),
    );
  }
}
