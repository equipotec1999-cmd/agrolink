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

/// Equipo de moderación (solo la cuenta dueña): invitar por correo, escribir el PIN de quien
/// aceptó y quitar.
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
              const Text(
                'Solo tú ves esta lista. Invita a alguien con su correo: le saldrá un aviso en su app y, al aceptar, '
                'un PIN que te dicta para terminar de agregarlo.',
                style: AppText.muted,
              ),
              const SizedBox(height: 16),
              AgroButton(
                label: 'Invitar moderador',
                icon: Icons.person_add_alt_1_rounded,
                tone: ButtonTone.lime,
                onTap: () async {
                  final sent = await _sheet(context, const _InviteSheet());
                  if (sent == true) ref.invalidate(moderatorsProvider);
                },
              ),
              const SizedBox(height: 18),
              team.when(
                loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
                error: (e, _) => EmptyState(icon: Icons.wifi_off_rounded, title: 'No pudimos cargar', message: '$e'),
                data: (team) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (team.invitations.isNotEmpty) ...[
                      const Text('Invitaciones pendientes', style: AppText.h3),
                      const SizedBox(height: 8),
                      for (final i in team.invitations)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: i.accepted ? AppColors.lime : AppColors.line, width: 1.2),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(i.name.isEmpty ? i.email : i.name, style: AppText.bodyStrong),
                              Text(i.email, style: AppText.muted.copyWith(fontSize: 12)),
                              const SizedBox(height: 6),
                              StatusPill(
                                label: i.accepted ? 'Aceptó: pídele su PIN' : 'Esperando que acepte',
                                color: i.accepted ? AppColors.success : AppColors.honey,
                              ),
                              const SizedBox(height: 10),
                              AgroButton(
                                label: 'Escribir su PIN',
                                icon: Icons.pin_outlined,
                                tone: i.accepted ? ButtonTone.lime : ButtonTone.light,
                                onTap: () async {
                                  final added = await _sheet(context, _AddModeratorSheet(email: i.email));
                                  if (added == true) ref.invalidate(moderatorsProvider);
                                },
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      const Text('Equipo', style: AppText.h3),
                      const SizedBox(height: 8),
                    ],
                    for (final m in team.members)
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

Future<bool?> _sheet(BuildContext context, Widget child) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => child,
    );

/// Paso 1 (dueño): invitar con el correo de la persona.
class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet();

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_email.text.contains('@')) return showAgroSnack(context, 'Escribe su correo', emoji: '⚠️');
    setState(() => _busy = true);
    try {
      final msg = await ref.read(teamRepositoryProvider).invite(_email.text);
      if (!mounted) return;
      showAgroSnack(context, msg, emoji: '📬');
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
          const Text('Invitar moderador', style: AppText.h2),
          const SizedBox(height: 6),
          const Text(
            'Escribe el correo con el que esa persona entra a AgroLink. Le saldrá un aviso en su pantalla; '
            'cuando acepte verá un PIN de 6 dígitos que te tiene que dictar.',
            style: AppText.muted,
          ),
          const SizedBox(height: 16),
          AgroTextField(label: 'Correo de la persona', controller: _email, keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 18),
          AgroButton(label: 'Enviar invitación', icon: Icons.send_rounded, tone: ButtonTone.lime, loading: _busy, onTap: _submit),
        ],
      ),
    );
  }
}

/// Paso 2 (dueño): escribir el PIN que le dictó la persona que aceptó.
class _AddModeratorSheet extends ConsumerStatefulWidget {
  const _AddModeratorSheet({required this.email});
  final String email;

  @override
  ConsumerState<_AddModeratorSheet> createState() => _AddModeratorSheetState();
}

class _AddModeratorSheetState extends ConsumerState<_AddModeratorSheet> {
  late final _email = TextEditingController(text: widget.email);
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
    if (_code.text.trim().length != 6) return showAgroSnack(context, 'El PIN tiene 6 dígitos', emoji: '⚠️');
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
          const Text('Escribir su PIN', style: AppText.h2),
          const SizedBox(height: 6),
          Text(
            'Cuando ${widget.email} acepte la invitación le saldrá un PIN de 6 dígitos (vence en 10 minutos). '
            'Escríbelo aquí para terminar de agregarlo.',
            style: AppText.muted,
          ),
          const SizedBox(height: 16),
          AgroTextField(
            label: 'PIN de su pantalla',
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

/// Pantalla de quien fue invitado a moderación: al abrirla acepta la invitación y muestra su PIN
/// (vence en 10 min) para dictárselo al dueño.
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
      final i = await ref.read(teamRepositoryProvider).acceptInvitation();
      ref.invalidate(myModeratorInvitationProvider);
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
                    child: Text('Invitación a moderación', style: AppText.h1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Aceptaste la invitación. Dicta este PIN al dueño de AgroLink para que termine de agregarte. '
              'En cuanto lo escriba, cierra y vuelve a abrir la app para ver Moderación.',
              style: AppText.muted,
            ),
            const SizedBox(height: 24),
            if (_error != null)
              EmptyState(icon: Icons.info_outline_rounded, title: 'Sin invitación', message: _error!)
            else if (invite == null || _loading)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
                decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    const Text('TU PIN',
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
                      expired ? 'El PIN venció' : 'Vence en ${mmss(left!)}',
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
                  label: 'Copiar PIN',
                  icon: Icons.copy_rounded,
                  tone: ButtonTone.light,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: invite.code));
                    showAgroSnack(context, 'PIN copiado', emoji: '📋');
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
