import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/location/device_location.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../application/chat_controller.dart';
import '../domain/chat.dart';

/// Hoja para compartir la ubicación real en el chat. Devuelve true si se envió.
Future<bool> showLocationSheet(BuildContext context, Conversation conversation) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(21))),
    builder: (_) => _LocationSheet(conversation: conversation),
  );
  return sent ?? false;
}

/// Abre Google Maps (la app si está instalada; si no, el navegador).
Future<void> openInMaps(BuildContext context, Uri uri) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showAgroSnack(context, 'No pudimos abrir Google Maps.', emoji: '⚠️');
  } catch (_) {
    if (context.mounted) showAgroSnack(context, 'No pudimos abrir Google Maps.', emoji: '⚠️');
  }
}

class _LocationSheet extends ConsumerStatefulWidget {
  const _LocationSheet({required this.conversation});
  final Conversation conversation;

  @override
  ConsumerState<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends ConsumerState<_LocationSheet> {
  final _label = TextEditingController();
  bool _sending = false;
  String? _error;

  static const _presets = ['Punto de entrega', 'Mi rancho', 'Mi ubicación actual'];

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final pos = await DeviceLocation.current(precise: true);
    if (!mounted) return;
    if (pos == null) {
      setState(() {
        _sending = false;
        _error = 'No pudimos obtener tu ubicación. Activa el GPS y da permiso de ubicación a AgroLink.';
      });
      return;
    }
    final error = await ref.read(chatProvider.notifier).sendLocation(
          widget.conversation.id,
          pos.latitude,
          pos.longitude,
          label: _label.text.trim().isEmpty ? null : _label.text.trim(),
        );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _sending = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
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
            Row(
              children: [
                const CategoryGlyph(value: 'location', size: 26, color: AppColors.lime),
                const SizedBox(width: 10),
                Expanded(child: Text('Compartir ubicación', style: AppText.h3)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Se enviará tu ubicación exacta de este momento. Solo la verá ${widget.conversation.counterpart}, '
              'y podrá abrirla en Google Maps para llegar. Mándala solo cuando ya vayan a cerrar el trato.',
              style: AppText.muted,
            ),
            const SizedBox(height: 16),
            const Text('NOMBRE DEL LUGAR (OPCIONAL)', style: AppText.overline),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _presets)
                  ChoiceChip(
                    label: Text(p),
                    selected: _label.text == p,
                    onSelected: (_) => setState(() => _label.text = _label.text == p ? '' : p),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _label,
              maxLength: 120,
              onChanged: (_) => setState(() {}),
              style: AppText.bodyStrong,
              decoration: InputDecoration(
                hintText: 'Ej. Entrada del rancho, junto al pozo',
                hintStyle: AppText.muted,
                counterText: '',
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
              label: _sending ? 'Obteniendo ubicación…' : 'Enviar mi ubicación',
              icon: Icons.my_location_rounded,
              loading: _sending,
              onTap: _sending ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}

/// Burbuja de ubicación compartida: nombre, coordenadas y botones a Google Maps.
class LocationBubble extends StatelessWidget {
  const LocationBubble({super.key, required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final loc = message.location!;
    final mine = message.mine;
    final fg = mine ? Colors.white : AppColors.text;
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: mine ? AppColors.forest : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mine ? Colors.transparent : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CategoryGlyph(value: 'location', size: 22, color: fg),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  loc.label ?? 'Ubicación compartida',
                  style: AppText.bodyStrong.copyWith(color: fg),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(loc.coords, style: AppText.muted.copyWith(fontSize: 11.5, color: fg.withValues(alpha: 0.75))),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MapButton(label: 'Ver en mapa', icon: Icons.map_outlined, onTap: () => openInMaps(context, loc.mapsUri)),
              if (!mine)
                _MapButton(
                  label: 'Cómo llegar',
                  icon: Icons.directions_rounded,
                  onTap: () => openInMaps(context, loc.directionsUri),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppColors.lime),
              const SizedBox(width: 6),
              Text(label, style: AppText.label.copyWith(color: AppColors.lime)),
            ],
          ),
        ),
      ),
    );
  }
}
