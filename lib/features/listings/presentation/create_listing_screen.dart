
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../my_listings/data/my_listings_repository.dart';
import '../../../core/location/device_location.dart';
import '../../../core/location/reverse_geocode.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/utils/document_picker.dart';
import '../data/local_drafts.dart';
import '../../../shared/widgets/category_glyphs.dart';
import '../../../shared/widgets/motion.dart';
import '../../../shared/widgets/product_art.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/catalog.dart';
import '../application/listing_draft_controller.dart';
import '../domain/listing_draft.dart';
import '../domain/listing_rules.dart';
import '../data/listing_repository.dart';
import '../../../shared/widgets/local_image.dart';
import '../../featured/data/featured_repository.dart';
import '../../featured/presentation/featured_sheets.dart';

class CreateListingScreen extends ConsumerStatefulWidget {
  const CreateListingScreen({super.key});

  @override
  ConsumerState<CreateListingScreen> createState() => _CreateListingScreenState();
}

class _CreateListingScreenState extends ConsumerState<CreateListingScreen> {
  late final PageController _pages;
  int _step = 0;
  bool _publishing = false;

  static const _titles = [
    ('¿Qué vas a vender?', 'Elige el tipo: la ficha se adapta a él.'),
    ('Lo básico', 'Título, precio y cantidad.'),
    ('Ficha técnica', 'Campos específicos de este producto.'),
    ('Fotos y documentos', 'Las publicaciones con fotos venden más.'),
    ('Ubicación', 'Solo mostramos municipio y distancia.'),
    ('Revisión', 'Así se verá tu publicación.'),
  ];

  @override
  void initState() {
    super.initState();
    // Al continuar un borrador guardado se abre en el paso donde se quedó.
    _step = ref.read(listingDraftProvider.notifier).resumeStep.clamp(0, _titles.length - 1);
    _pages = PageController(initialPage: _step);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Salir del asistente: si hay algo escrito, ofrece guardarlo en «Mis borradores» (7 días).
  Future<void> _exit() async {
    final ctrl = ref.read(listingDraftProvider.notifier);
    final draft = ref.read(listingDraftProvider);
    if (!draftHasContent(draft)) {
      ctrl.reset();
      if (mounted) context.pop();
      return;
    }
    // En la web no hay borradores (se guardan en el teléfono): solo confirmar la salida.
    if (kIsWeb) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('¿Salir sin publicar?'),
          content: const Text('Se perderá lo que llevas. Los borradores solo se guardan en la app del teléfono.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Seguir editando')),
            TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Salir')),
          ],
        ),
      );
      if (leave != true || !mounted) return;
      ctrl.reset();
      if (mounted) context.pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Guardar borrador?'),
        content: const Text(
          'Lo encuentras en Perfil › Mis borradores para terminarlo después. Se borra solo a los 7 días.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop('discard'), child: const Text('Descartar')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Seguir editando')),
          TextButton(onPressed: () => Navigator.of(dialog).pop('save'), child: const Text('Guardar')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'save') {
      try {
        await ref.read(localDraftsRepositoryProvider).save(draft, id: ctrl.localId, step: _step);
        ref.invalidate(localDraftsProvider);
        if (mounted) showAgroSnack(context, 'Borrador guardado en Mis borradores', emoji: '💾');
      } catch (_) {
        if (mounted) showAgroSnack(context, 'No se pudo guardar el borrador', emoji: '⚠️');
        return;
      }
    }
    ctrl.reset();
    if (mounted) context.pop();
  }

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    _pages.animateToPage(step, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  void _next() {
    final draft = ref.read(listingDraftProvider);
    final catalog = ref.read(catalogProvider);
    final type = draft.productTypeId == null ? null : catalog.type(draft.productTypeId!);
    // No se avanza con campos obligatorios vacíos: se dice exactamente cuáles faltan.
    final issues = stepIssues(_step, draft, type);
    if (issues.isNotEmpty) {
      HapticFeedback.mediumImpact();
      _showIssues(issues);
      return;
    }
    if (_step < _titles.length - 1) {
      _go(_step + 1);
    } else {
      _publish();
    }
  }

  void _showIssues(List<String> issues) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Antes de continuar, completa:', style: AppText.h3),
            const SizedBox(height: 10),
            for (final i in issues)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.error_outline_rounded, size: 18, color: AppColors.danger),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(i, style: AppText.bodyText)),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            AgroButton(label: 'Entendido', onTap: () => Navigator.pop(c)),
          ],
        ),
      ),
    );
  }

  Future<void> _publish() async {
    final draft = ref.read(listingDraftProvider);
    final catalog = ref.read(catalogProvider);
    final type = catalog.type(draft.productTypeId!); // canPublish ya lo garantiza

    if (!draft.hasLocation) {
      showAgroSnack(context, 'Comparte tu ubicación en el paso anterior para publicar', emoji: '📍');
      return;
    }

    HapticFeedback.heavyImpact();
    setState(() => _publishing = true);
    try {
      final published = await ref.read(listingRepositoryProvider).publishDraft(
            draft,
            type,
            lat: draft.lat!,
            lng: draft.lng!,
          );
      if (!mounted) return;
      // true = «Ver mi publicación». La navegación se hace aquí, después de cerrar el
      // cuadro: si el cuadro abría el detalle y luego esta pantalla hacía pop, el pop
      // cerraba el detalle recién abierto y se regresaba al inicio.
      final canFeature = ref.read(featuredSalesEnabledProvider).value ?? false;
      final choice = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => _PublishedDialog(canFeature: canFeature),
      );
      if (!mounted) return;
      // Destacar al terminar de publicar (solo si la venta de destacados está abierta).
      if (choice == 'feature') {
        await showFeatureOfferSheet(context, listingId: published.id, listingTitle: published.title);
        if (!mounted) return;
      }
      final savedId = ref.read(listingDraftProvider.notifier).localId;
      if (savedId != null) {
        await ref.read(localDraftsRepositoryProvider).delete(savedId);
        ref.invalidate(localDraftsProvider);
      }
      if (!mounted) return;
      ref.read(listingDraftProvider.notifier).reset();
      ref.invalidate(myListingsProvider);
      if (choice == 'view') {
        context.pushReplacement('/listing/${published.id}');
      } else {
        context.pop();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showAgroSnack(context, e.message, emoji: '⚠️');
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final completeness = ref.watch(draftCompletenessProvider);
    final draftNow = ref.watch(listingDraftProvider);
    final typeNow = draftNow.productTypeId == null ? null : ref.watch(catalogProvider).type(draftNow.productTypeId!);
    final stepReady = _step == _titles.length - 1 || stepIssues(_step, draftNow, typeNow).isEmpty;
    final (title, subtitle) = _titles[_step];
    final isLast = _step == _titles.length - 1;

    return PopScope(
      // El botón «atrás» del teléfono pasa por el mismo «¿Guardar borrador?».
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.close_rounded,
                    onTap: _exit,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PASO ${_step + 1} DE ${_titles.length}', style: AppText.overline),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: (_step + 1) / _titles.length),
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeOutCubic,
                            builder: (context, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 7,
                              backgroundColor: AppColors.sand,
                              valueColor: const AlwaysStoppedAnimation(AppColors.forest),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _PercentBadge(ratio: completeness.ratio),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                    child: child,
                  ),
                ),
                child: SizedBox(
                  key: ValueKey(_step),
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.h1),
                      const SizedBox(height: 4),
                      Text(subtitle, style: AppText.muted),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: const [
                  _TypeStep(),
                  _BasicsStep(),
                  _AttributesStep(),
                  _MediaStep(),
                  _LocationStep(),
                  _ReviewStep(),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    child: _step == 0
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: AgroButton(
                              label: 'Atrás',
                              tone: ButtonTone.light,
                              expand: false,
                              onTap: () => _go(_step - 1),
                            ),
                          ),
                  ),
                  Expanded(
                    child: AgroButton(
                      label: isLast ? 'Enviar a revisión' : 'Continuar',
                      icon: isLast ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                      // Gris mientras falte algo del paso; al tocarlo dice qué falta.
                      tone: isLast ? ButtonTone.lime : (stepReady ? ButtonTone.dark : ButtonTone.light),
                      loading: isLast && _publishing,
                      onTap: (isLast && (!completeness.canPublish || _publishing)) ? null : _next,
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

class _PercentBadge extends StatelessWidget {
  const _PercentBadge({required this.ratio});
  final double ratio;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: ratio),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: v,
                strokeWidth: 4.5,
                backgroundColor: AppColors.sand,
                valueColor: AlwaysStoppedAnimation(v >= 1 ? AppColors.success : AppColors.forest),
                strokeCap: StrokeCap.round,
              ),
            ),
            Text('${(v * 100).round()}%', style: AppText.label.copyWith(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────── Paso 1: tipo
class _TypeStep extends ConsumerWidget {
  const _TypeStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final draft = ref.watch(listingDraftProvider);
    final ctrl = ref.read(listingDraftProvider.notifier);
    final categoryId = draft.categoryId ?? catalog.categories.first.id;
    final types = catalog.typesOf(categoryId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in catalog.categories)
              AgroChip(
                dense: true,
                emoji: c.emoji,
                label: c.name,
                selected: c.id == categoryId,
                onTap: () => ctrl.selectCategory(c.id),
              ),
          ],
        ),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.9,
          children: [
            for (var i = 0; i < types.length; i++)
              FadeSlideIn(
                key: ValueKey('${categoryId}_${types[i].id}'),
                delay: Duration(milliseconds: 40 * i),
                child: _TypeCard(
                  type: types[i],
                  selected: draft.productTypeId == types[i].id,
                  onTap: () => ctrl.selectType(types[i]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(18)),
          child: const Row(
            children: [
              CategoryGlyph(value: 'idea', size: 20, color: AppColors.honey),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Los tipos y sus campos vienen del catálogo del servidor: se pueden agregar nuevos sin actualizar la app.',
                  style: TextStyle(fontFamily: AppText.body, fontSize: 12, color: AppColors.text, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.type, required this.selected, required this.onTap});

  final ProductType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Expanded(
              child: ProductArt(emoji: type.emoji, colorKey: type.categoryId, radius: 20, emojiSize: 34),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                type.name,
                style: AppText.label.copyWith(color: selected ? AppColors.lime : AppColors.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────── Paso 2: básicos
class _BasicsStep extends ConsumerStatefulWidget {
  const _BasicsStep();

  @override
  ConsumerState<_BasicsStep> createState() => _BasicsStepState();
}

class _BasicsStepState extends ConsumerState<_BasicsStep> {
  bool _customUnit = false;

  /// Unidad que queda sola al elegir la forma de venta (por kg → kg; colmenas → colmena…).
  String _autoUnit(ProductType t, PriceType p) {
    final implied = _impliedUnit(p);
    if (implied != null) return implied;
    final choices = unitChoices(t, p);
    return choices.length == 1 ? choices.first : '';
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(listingDraftProvider);
    final ctrl = ref.read(listingDraftProvider.notifier);
    final catalog = ref.watch(catalogProvider);
    final type = draft.productTypeId == null ? null : catalog.type(draft.productTypeId!);
    final p = draft.priceType;
    final choices = type == null ? const <String>[] : unitChoices(type, p);
    final unitIsChip = choices.contains(draft.unit.trim());
    final allowsOther = type != null && !isAnimal(type) && type.categoryId != 'apicultura';
    final showCustom = allowsOther && (_customUnit || (draft.unit.trim().isNotEmpty && !unitIsChip));
    // Solo se pregunta la unidad si hay de dónde escoger.
    final asksUnit = (p == PriceType.perUnit || p == PriceType.quote) && (choices.length > 1 || allowsOther);
    final lotUnitChoices = type == null ? const <String>[] : lotUnits(type);
    final weighs = weighsAnimals(draft, type);

    // Unidad única o del lote ya conocida: se fija sin preguntar.
    if (type != null && p != null) {
      final auto = _autoUnit(type, p);
      final fixUnit = auto.isNotEmpty && draft.unit.trim().isEmpty && !asksUnit;
      final fixLot = draft.saleIsLot && lotUnitChoices.length == 1 && draft.lotUnit != lotUnitChoices.first;
      if (fixUnit || fixLot) {
        WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.edit((d) => d.copyWith(
              unit: fixUnit ? auto : d.unit,
              lotUnit: fixLot ? lotUnitChoices.first : d.lotUnit,
            )));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        AgroTextField(
          label: 'Título *',
          hint: type == null ? 'Ej. Novillos Brahman' : 'Ej. ${type.name} de primera',
          initialValue: draft.title,
          onChanged: (v) => ctrl.edit((d) => d.copyWith(title: v)),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 4),
          child: Text(
            draft.title.trim().length >= 8 ? ' ' : 'Mínimo 8 letras (${draft.title.trim().length}/8)',
            style: AppText.muted.copyWith(fontSize: 11.5),
          ),
        ),
        const SizedBox(height: 10),
        AgroTextField(
          label: 'Descripción',
          hint: 'Lo que no cabe en la ficha: manejo, alimentación, entrega…',
          initialValue: draft.description,
          maxLines: 4,
          onChanged: (v) => ctrl.edit((d) => d.copyWith(description: v)),
        ),
        const SizedBox(height: 20),
        const Text('¿Cómo lo vendes? *', style: AppText.label),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in (type?.priceTypes ?? PriceType.values).where((t) => t != PriceType.negotiable))
              AgroChip(
                dense: true,
                label: option.label,
                selected: p == option,
                onTap: () {
                  setState(() => _customUnit = false);
                  // Cambiar la forma de venta reinicia lo que depende de ella.
                  ctrl.edit((d) => d.copyWith(
                        priceType: option,
                        isLot: option == PriceType.perLot,
                        unit: type == null ? '' : _autoUnit(type, option),
                        lotSize: option == PriceType.perLot ? d.lotSize : '',
                        lotUnit: option == PriceType.perLot ? d.lotUnit : '',
                        quantityInTons: option == PriceType.perKg ? d.quantityInTons : false,
                      ));
                },
              ),
          ],
        ),
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 2),
            child: Text(_priceTypeHelp(p, type), style: AppText.muted.copyWith(fontSize: 12)),
          ),

        if (asksUnit && type != null) ...[
          const SizedBox(height: 18),
          const Text('¿En qué unidad lo vendes? *', style: AppText.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in choices)
                AgroChip(
                  dense: true,
                  label: u,
                  selected: !showCustom && draft.unit.trim() == u,
                  onTap: () {
                    setState(() => _customUnit = false);
                    ctrl.edit((d) => d.copyWith(unit: u));
                  },
                ),
              if (allowsOther)
                AgroChip(
                  dense: true,
                  label: 'Otra',
                  selected: showCustom,
                  onTap: () {
                    setState(() => _customUnit = true);
                    ctrl.edit((d) => d.copyWith(unit: ''));
                  },
                ),
            ],
          ),
          if (showCustom) ...[
            const SizedBox(height: 10),
            AgroTextField(
              label: 'Unidad',
              hint: 'Ej. manojo, docena, rollo',
              icon: Icons.straighten_rounded,
              initialValue: unitIsChip ? '' : draft.unit,
              inputFormatters: [LengthLimitingTextInputFormatter(30)],
              onChanged: (v) => ctrl.edit((d) => d.copyWith(unit: v)),
            ),
          ],
        ],

        // Lote: qué trae cada uno (en animales solo cuántos).
        if (draft.saleIsLot && type != null) ...[
          const SizedBox(height: 18),
          Text(lotUnitChoices.length == 1 ? '¿Cuántos ${lotUnitChoices.first} trae cada lote? *' : '¿Qué trae cada lote? *',
              style: AppText.label),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: AgroTextField(
                  label: 'Cantidad',
                  initialValue: draft.lotSize,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(lotSize: v)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: lotUnitChoices.length == 1
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(lotUnitChoices.first, style: AppText.bodyStrong),
                        )
                      : Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final u in lotUnitChoices)
                              AgroChip(
                                dense: true,
                                label: u,
                                selected: draft.lotUnit == u,
                                onTap: () => ctrl.edit((d) => d.copyWith(lotUnit: u)),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ],

        // Animales por kg: cabezas + peso promedio; los kilos se calculan solos.
        if (weighs) ...[
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AgroTextField(
                  label: 'Animales *',
                  icon: Icons.tag_rounded,
                  initialValue: draft.headCount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(headCount: v)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AgroTextField(
                  label: 'Peso promedio *',
                  icon: Icons.monitor_weight_outlined,
                  suffixText: 'kg',
                  initialValue: draft.avgWeight,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(avgWeight: v)),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (p != PriceType.quote)
              Expanded(
                child: AgroTextField(
                  label: '${_priceLabel(p, draft)} *',
                  icon: Icons.attach_money_rounded,
                  initialValue: draft.price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  suffixText: _priceSuffix(p, draft),
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(price: v)),
                ),
              ),
            if (p != PriceType.quote && !weighs) const SizedBox(width: 12),
            if (!weighs)
              Expanded(
                child: AgroTextField(
                  label: '${_quantityLabel(p, draft.effectiveUnit, inTons: draft.quantityInTons)} *',
                  icon: Icons.inventory_2_outlined,
                  initialValue: draft.quantity,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(quantity: v)),
                ),
              ),
          ],
        ),
        // Cosecha y miel por kg: se puede capturar en toneladas (la app convierte ×1000).
        if (p == PriceType.perKg && !weighs) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Mi cantidad está en:', style: AppText.muted.copyWith(fontSize: 12.5)),
              const SizedBox(width: 10),
              AgroChip(
                dense: true,
                label: 'kg',
                selected: !draft.quantityInTons,
                onTap: () => ctrl.edit((d) => d.copyWith(quantityInTons: false)),
              ),
              const SizedBox(width: 6),
              AgroChip(
                dense: true,
                label: 'toneladas',
                selected: draft.quantityInTons,
                onTap: () => ctrl.edit((d) => d.copyWith(quantityInTons: true)),
              ),
            ],
          ),
          if (draft.quantityInTons && (double.tryParse(draft.quantity) ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(
                '= ${formatQuantity((double.tryParse(draft.quantity) ?? 0) * 1000)} kg',
                style: AppText.muted.copyWith(fontSize: 12),
              ),
            ),
        ],
        const SizedBox(height: 16),
        if (p != PriceType.quote)
          _ToggleTile(
            title: 'Acepto ofertas',
            subtitle: 'Los compradores pueden proponerte otro precio',
            value: draft.negotiable,
            onChanged: (v) => ctrl.edit((d) => d.copyWith(negotiable: v)),
          ),
        // Entrega: si el vendedor puede llevarlo, cobra su viaje aparte del producto.
        _ToggleTile(
          title: 'Yo puedo llevarlo',
          subtitle: 'Cobras tu viaje aparte del precio del producto',
          value: draft.sellerDelivery,
          onChanged: (v) => ctrl.edit((d) => d.copyWith(sellerDelivery: v)),
        ),
        if (draft.sellerDelivery) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: AgroTextField(
                  label: 'Monto de tu viaje *',
                  icon: Icons.local_shipping_outlined,
                  initialValue: draft.deliveryCost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(deliveryCost: v)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: AgroTextField(
                  label: 'Hasta (km)',
                  icon: Icons.route_outlined,
                  initialValue: draft.deliveryRadiusKm,
                  keyboardType: TextInputType.number,
                  onChanged: (v) => ctrl.edit((d) => d.copyWith(deliveryRadiusKm: v)),
                ),
              ),
            ],
          ),
          if (draft.deliveryIncomplete)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(
                'Escribe cuánto cobras por llevarlo (pon 0 si es gratis).',
                style: AppText.muted.copyWith(fontSize: 12, color: AppColors.danger),
              ),
            ),
        ],
        _SalePreview(draft: draft),
      ],
    );
  }
}

/// «Así lo verá el comprador»: una línea que junta precio, unidad y cantidad para detectar errores.
class _SalePreview extends StatelessWidget {
  const _SalePreview({required this.draft});
  final ListingDraft draft;

  @override
  Widget build(BuildContext context) {
    final p = draft.priceType;
    final heads = draft.headLine != null;
    final qty = heads ? draft.quantityForApi : double.tryParse(draft.quantity);
    if (p == null || qty == null || qty <= 0) return const SizedBox.shrink();
    final price = double.tryParse(draft.price);
    final unit = draft.effectiveUnit;
    final priceText = p == PriceType.quote
        ? 'Precio a cotizar'
        : (price == null ? '' : '${formatMoney(price)} ${_priceSuffix(p, draft) ?? ''}'.trim());
    final qtyText = switch (p) {
      PriceType.perLot => '${formatQuantity(qty)} lote(s)${draft.lotLine != null ? ' · ${draft.lotLine!.replaceFirst('Cada lote incluye: ', 'de ').replaceAll('.', '')} c/u' : ''}',
      PriceType.perKg => heads
          ? '${formatLotAmount(draft.headCount)} animales · ≈${formatQuantity(draft.quantityForApi)} kg'
              '${price != null ? ' · ≈${formatMoney(price * (double.tryParse(draft.avgWeight) ?? 0))} por animal' : ''}'
          : '${formatQuantity(draft.quantityForApi)} kg disponibles',
      _ => '${formatQuantity(qty)} $unit disponibles',
    };
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.forest.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.forest.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.visibility_outlined, size: 18, color: AppColors.leaf),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [if (priceText.isNotEmpty) priceText, qtyText].join(' · '),
              style: AppText.bodyText.copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Para tipos de precio con unidad implícita devuelve la unidad que va al borrador.
/// Por unidad y cotización devuelven null: el vendedor la elige.
String? _impliedUnit(PriceType? p) => switch (p) {
      PriceType.perAnimal => 'animal',
      PriceType.perKg => 'kg',
      PriceType.perLot => 'lote',
      _ => null,
    };

String _priceTypeHelp(PriceType p, ProductType? t) => switch (p) {
      PriceType.perKg => isAnimal(t)
          ? 'Precio por kilo en pie: dinos cuántos animales y su peso promedio; los kilos se calculan solos.'
          : 'El comprador paga por cada kilo.',
      PriceType.perAnimal => 'Precio por cabeza.',
      PriceType.perLot => 'Vendes paquetes cerrados: dinos qué trae cada lote y cuántos tienes.',
      PriceType.perUnit => 'Precio por pieza, caja, frasco… tú eliges la unidad.',
      PriceType.quote => 'Sin precio publicado: los compradores te piden cotización por chat.',
      PriceType.fixed => 'Un solo precio por todo.',
      PriceType.negotiable => '',
    };

String _priceLabel(PriceType? p, ListingDraft d) => switch (p) {
      PriceType.perKg => 'Precio por kg',
      PriceType.perAnimal => 'Precio por animal',
      PriceType.perLot => 'Precio por lote',
      PriceType.perUnit => d.unit.trim().isEmpty ? 'Precio por unidad' : 'Precio por ${d.unit.trim()}',
      _ => 'Precio (MXN)',
    };

String? _priceSuffix(PriceType? p, ListingDraft d) =>
    p == PriceType.perUnit && d.unit.trim().isNotEmpty ? '/${d.unit.trim()}' : p?.suffix;

/// Etiqueta de la cantidad disponible según cómo se vende.
String _quantityLabel(PriceType? p, String unit, {bool inTons = false}) => switch (p) {
      PriceType.perAnimal => 'Animales disponibles',
      PriceType.perKg => inTons ? 'Cantidad (ton)' : 'Cantidad (kg)',
      PriceType.perLot => 'Lotes disponibles',
      _ => unit.trim().isEmpty ? 'Cantidad' : 'Cantidad (${unit.trim()})',
    };

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({required this.title, required this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line, width: 1.2)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong),
                Text(subtitle, style: AppText.muted.copyWith(fontSize: 12)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.forest,
            activeThumbColor: AppColors.lime,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Paso 3: atributos dinámicos
class _AttributesStep extends ConsumerWidget {
  const _AttributesStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(listingDraftProvider);
    final catalog = ref.watch(catalogProvider);
    if (draft.productTypeId == null) {
      return const EmptyState(
        icon: Icons.category_outlined,
        title: 'Primero elige un tipo',
        message: 'La ficha depende del producto.',
      );
    }
    final type = catalog.type(draft.productTypeId!);
    // Fuera de la ficha lo que ya se contestó en «Lo básico» o no aplica a la forma de venta.
    final answeredMap = answeredInBasics(draft, type);
    final answered = type.attributes.where((a) => answeredMap.containsKey(a.key)).toList();
    final groups = <AttributeGroup, List<AttributeDef>>{};
    for (final a in type.attributes) {
      if (!attributeVisible(a, draft, type)) continue;
      groups.putIfAbsent(a.group, () => []).add(a);
    }
    final requiredCount = groups.values.expand((l) => l).where((a) => a.required).length;

    return ListView(
      key: ValueKey(type.id),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: ProductArt(emoji: type.emoji, colorKey: type.categoryId, radius: 12, emojiSize: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${type.name} · $requiredCount campos obligatorios (*)',
                style: AppText.bodyStrong,
              ),
            ),
          ],
        ),
        for (final a in answered)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '${attributeLabel(a, draft, type)}: ${answeredMap[a.key]}${a.unit != null ? ' ${a.unit}' : ''} (de «Lo básico»)',
              style: AppText.muted.copyWith(fontSize: 12.5),
            ),
          ),
        if (isAnimal(type) && isGroup(draft, type))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Vendes varios animales: captura los datos promedio. Si son de ambos sexos, elige «Mixto».',
              style: AppText.muted.copyWith(fontSize: 12.5),
            ),
          ),
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 4),
            child: Text(entry.key.label.toUpperCase(), style: AppText.overline),
          ),
          for (final a in entry.value)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _DynamicField(def: a, value: draft.attributes[a.key] ?? ''),
            ),
        ],
      ],
    );
  }
}

/// Renderiza el control correcto según el tipo de dato del atributo.
class _DynamicField extends ConsumerWidget {
  const _DynamicField({required this.def, required this.value});

  final AttributeDef def;
  final String value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(listingDraftProvider.notifier);
    final draft = ref.watch(listingDraftProvider);
    final type = draft.productTypeId == null ? null : ref.watch(catalogProvider).type(draft.productTypeId!);
    final baseLabel = attributeLabel(def, draft, type);
    final label = def.required ? '$baseLabel *' : baseLabel;
    final unit = def.unit;

    switch (def.type) {
      case AttributeDataType.select:
      case AttributeDataType.boolean:
        final options = attributeOptions(def, draft, type);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(label, style: AppText.label),
            ),
            if (def.hint != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(def.hint!, style: AppText.muted.copyWith(fontSize: 11.5)),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in options)
                  AgroChip(
                    dense: true,
                    label: o,
                    selected: value == o,
                    onTap: () => ctrl.setAttribute(def.key, value == o ? '' : o),
                  ),
              ],
            ),
          ],
        );
      case AttributeDataType.number:
        return AgroTextField(
          label: label,
          initialValue: value,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          suffixText: unit,
          onChanged: (v) => ctrl.setAttribute(def.key, v),
        );
      case AttributeDataType.text:
        return AgroTextField(
          label: label,
          initialValue: value,
          onChanged: (v) => ctrl.setAttribute(def.key, v),
        );
      case AttributeDataType.date:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(label, style: AppText.label),
            ),
            Pressable(
              scale: 0.98,
              onTap: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  firstDate: DateTime(now.year - 5),
                  lastDate: DateTime(now.year + 1),
                  initialDate: now,
                );
                if (picked != null) {
                  ctrl.setAttribute(def.key, '${picked.day}/${picked.month}/${picked.year}');
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line, width: 1.2),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.event_rounded, color: AppColors.muted, size: 20),
                    const SizedBox(width: 12),
                    Text(value.isEmpty ? 'Elegir fecha' : value, style: value.isEmpty ? AppText.muted : AppText.bodyStrong),
                  ],
                ),
              ),
            ),
          ],
        );
    }
  }
}

// ─────────────────────────────── Paso 4: fotos y documentos
class _MediaStep extends ConsumerWidget {
  const _MediaStep();

  Future<void> _addPhoto(WidgetRef ref) async {
    // Selector de fotos del sistema (Android 13+ no pide permiso de galería
    // para esto; en versiones viejas sí lo pide image_picker por su cuenta).
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2000);
    if (file != null) ref.read(listingDraftProvider.notifier).addPhoto(file.path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(listingDraftProvider);
    final ctrl = ref.read(listingDraftProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            Pressable(
              onTap: draft.photos.length >= 10 ? null : () => _addPhoto(ref),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_a_photo_rounded, color: AppColors.lime, size: 26),
                    const SizedBox(height: 6),
                    Text('${draft.photos.length}/10', style: AppText.label.copyWith(color: Colors.white)),
                  ],
                ),
              ),
            ),
            for (var i = 0; i < draft.photos.length; i++)
              FadeSlideIn(
                key: ValueKey('photo-${draft.photos[i]}'),
                offset: 10,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: localImage(draft.photos[i], fit: BoxFit.cover, cacheWidth: 480),
                      ),
                    ),
                    if (i == 0)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: StatusPill(label: 'Portada', color: AppColors.lime),
                      ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: CircleIconButton(
                        icon: Icons.close_rounded,
                        size: 26,
                        onTap: () => ctrl.removePhoto(i),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Elige fotos reales de tu galería. La primera es la portada; se suben al publicar.',
          style: AppText.muted.copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 26),
        const Text('DOCUMENTACIÓN (OPCIONAL)', style: AppText.overline),
        const SizedBox(height: 10),
        for (var i = 0; i < draft.documents.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line, width: 1.2)),
            child: Row(
              children: [
                Icon(
                  draft.documents[i].name.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                  color: AppColors.sky,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(draft.documents[i].name,
                      style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const StatusPill(label: 'Pendiente', color: AppColors.honey),
                IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
                  onPressed: () => ctrl.removeDocument(i),
                ),
              ],
            ),
          ),
        AgroButton(
          label: draft.documents.length >= 5 ? 'Máximo 5 documentos' : 'Subir documento',
          icon: Icons.upload_file_rounded,
          tone: ButtonTone.light,
          onTap: draft.documents.length >= 5
              ? null
              : () async {
                  final doc = await pickListingDocument(context);
                  if (doc != null) ctrl.addDocument(doc);
                },
        ),
        const SizedBox(height: 8),
        Text(
          'PDF o imagen, hasta 10 MB. Se suben al publicar y quedan "Pendiente" hasta que un verificador los revise.',
          style: AppText.muted.copyWith(fontSize: 11.5),
        ),
      ],
    );
  }
}

// ─────────────────────────────── Paso 5: ubicación
class _LocationStep extends ConsumerStatefulWidget {
  const _LocationStep();

  @override
  ConsumerState<_LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends ConsumerState<_LocationStep> {
  static const _states = ['Yucatán', 'Campeche', 'Quintana Roo', 'Tabasco', 'Chiapas', 'Veracruz', 'Jalisco', 'Sonora'];
  bool _locating = false;
  // Cambia al autocompletar para reconstruir los campos (initialValue solo se lee al crearlos).
  int _fill = 0;

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    final position = await DeviceLocation.current();
    if (!mounted) return;
    if (position == null) {
      setState(() => _locating = false);
      showAgroSnack(context, 'No se pudo obtener tu ubicación. Revisa permisos y GPS.', emoji: '📍');
      return;
    }
    final ctrl = ref.read(listingDraftProvider.notifier);
    ctrl.edit((d) => d.copyWith(lat: position.latitude, lng: position.longitude));

    // Autocompleta estado, municipio y código postal a partir del GPS.
    final place = await reverseGeocode(position.latitude, position.longitude);
    if (!mounted) return;
    setState(() => _locating = false);
    if (place != null) {
      ctrl.edit((d) => d.copyWith(
            state: place.state != null && _states.contains(place.state) ? place.state : null,
            municipality: place.municipality,
            postalCode: place.postalCode,
          ));
      setState(() => _fill++);
    }
    showAgroSnack(
      context,
      place?.municipality != null ? 'Ubicación capturada: ${place!.municipality}' : 'Ubicación capturada. Escribe tu municipio y CP.',
      emoji: '📍',
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(listingDraftProvider);
    final ctrl = ref.read(listingDraftProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        const Text('Estado', style: AppText.label),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _states)
              AgroChip(
                dense: true,
                label: s,
                selected: draft.state == s,
                onTap: () => ctrl.edit((d) => d.copyWith(state: s)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        AgroTextField(
          key: ValueKey('mun$_fill'),
          label: 'Municipio',
          icon: Icons.location_city_rounded,
          hint: 'Ej. Tizimín',
          initialValue: draft.municipality,
          onChanged: (v) => ctrl.edit((d) => d.copyWith(municipality: v)),
        ),
        const SizedBox(height: 16),
        AgroTextField(
          key: ValueKey('cp$_fill'),
          label: 'Código postal',
          icon: Icons.markunread_mailbox_outlined,
          hint: '97700',
          initialValue: draft.postalCode,
          keyboardType: TextInputType.number,
          onChanged: (v) => ctrl.edit((d) => d.copyWith(postalCode: v)),
        ),
        const SizedBox(height: 20),
        AgroButton(
          label: draft.hasLocation ? 'Ubicación capturada ✓' : 'Usar mi ubicación actual',
          icon: Icons.my_location_rounded,
          tone: draft.hasLocation ? ButtonTone.light : ButtonTone.dark,
          loading: _locating,
          onTap: _locating ? null : _useCurrentLocation,
        ),
        const SizedBox(height: 8),
        Text(
          'Necesaria para publicar: el backend calcula la distancia aproximada con esto.',
          style: AppText.muted.copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.privacy_tip_outlined, color: AppColors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Tu ubicación exacta nunca se muestra. Los compradores solo ven municipio y distancia aproximada.',
                  style: AppText.muted.copyWith(color: Colors.white70, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────── Paso 6: revisión
class _ReviewStep extends ConsumerWidget {
  const _ReviewStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(draftCompletenessProvider);
    final pct = (c.ratio * 100).round();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        const _DraftPreviewCard(),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line, width: 1.2)),
          child: Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: c.ratio),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: v,
                          strokeWidth: 9,
                          strokeCap: StrokeCap.round,
                          backgroundColor: AppColors.sand,
                          valueColor: AlwaysStoppedAnimation(c.canPublish ? AppColors.success : AppColors.honey),
                        ),
                      ),
                      Text('${(v * 100).round()}%', style: AppText.h2),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.canPublish ? '¡Lista para revisión!' : 'Casi lista', style: AppText.h3),
                    const SizedBox(height: 4),
                    Text(
                      c.canPublish
                          ? 'Un moderador la revisará antes de publicarla.'
                          : 'Completa los campos obligatorios ($pct%). No se publican fichas incompletas.',
                      style: AppText.muted.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final s in c.sections)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line, width: 1.2)),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Icon(
                    s.complete
                        ? Icons.check_circle_rounded
                        : (s.optional ? Icons.error_outline_rounded : Icons.radio_button_unchecked_rounded),
                    key: ValueKey('${s.label}-${s.complete}'),
                    color: s.complete ? AppColors.success : (s.optional ? AppColors.honey : AppColors.muted),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(s.label, style: AppText.bodyStrong)),
                Text(
                  s.optional && !s.complete ? 'Recomendado' : '${s.done > s.total ? s.total : s.done}/${s.total}',
                  style: AppText.muted.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Antes de publicarse, un moderador la revisa. Podrás ver su estado y la vista previa en Mis publicaciones.',
          style: AppText.muted.copyWith(fontSize: 12),
        ),
      ],
    );
  }
}

/// Cómo se verá la publicación con lo capturado hasta ahora (foto, precio, título, lugar).
class _DraftPreviewCard extends ConsumerWidget {
  const _DraftPreviewCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(listingDraftProvider);
    final catalog = ref.watch(catalogProvider);
    final type = draft.productTypeId == null ? null : catalog.type(draft.productTypeId!);

    final amount = double.tryParse(draft.price.replaceAll(',', '.'));
    final price = draft.priceType == PriceType.quote ? 'Cotizar' : (amount == null ? 'Sin precio' : formatMoney(amount));
    final suffix = _priceSuffix(draft.priceType, draft) ?? '';
    final where = [draft.municipality.trim(), draft.state.trim()].where((e) => e.isNotEmpty).join(', ');
    final n = draft.headLine != null ? draft.quantityForApi : double.tryParse(draft.quantity.trim());
    final qty = n == null
        ? null
        : switch (draft.priceType) {
            PriceType.perLot => '${formatQuantity(n)} lote(s)',
            PriceType.perKg => draft.headLine != null
                ? '${formatLotAmount(draft.headCount)} animales'
                : '${formatQuantity(draft.quantityForApi)} kg',
            _ => '${formatQuantity(n)} ${draft.effectiveUnit}'.trim(),
          };

    final art = ProductArt(emoji: type?.emoji ?? '📦', colorKey: draft.categoryId ?? '', radius: 0, emojiSize: 72);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 190,
            width: double.infinity,
            child: draft.photos.isEmpty
                ? art
                : localImage(
                    draft.photos.first,
                    fit: BoxFit.cover,
                    cacheWidth: 1200,
                    errorBuilder: (context, error, stack) => art,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: price, style: AppText.price.copyWith(fontSize: 26)),
                    if (suffix.isNotEmpty)
                      TextSpan(text: ' $suffix', style: AppText.muted.copyWith(fontSize: 15)),
                  ]),
                ),
                const SizedBox(height: 6),
                Text(draft.title.trim().isEmpty ? 'Sin título todavía' : draft.title.trim(), style: AppText.h3),
                for (final line in [draft.lotLine, draft.headLine].whereType<String>()) ...[
                  const SizedBox(height: 4),
                  Text(line, style: AppText.muted.copyWith(fontSize: 12.5)),
                ],
                if (where.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.place_rounded, size: 15, color: AppColors.forest),
                    const SizedBox(width: 4),
                    Expanded(child: Text(where, style: AppText.muted.copyWith(fontSize: 12.5))),
                  ]),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (qty != null) StatusPill(label: qty, color: AppColors.forest, icon: Icons.scale_outlined),
                    if (draft.negotiable) const StatusPill(label: 'Negociable', color: AppColors.forest, icon: Icons.handshake_outlined),
                    if (draft.saleIsLot) const StatusPill(label: 'Lote', color: AppColors.forest, icon: Icons.inventory_2_outlined),
                    if (draft.photos.isNotEmpty)
                      StatusPill(label: '${draft.photos.length} foto(s)', color: AppColors.forest, icon: Icons.photo_outlined),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PublishedDialog extends StatefulWidget {
  const _PublishedDialog({this.canFeature = false});

  final bool canFeature;

  @override
  State<_PublishedDialog> createState() => _PublishedDialogState();
}

class _PublishedDialogState extends State<_PublishedDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(21)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: CurvedAnimation(parent: _c, curve: Curves.elasticOut),
              child: Container(
                width: 92,
                height: 92,
                decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 52, color: AppColors.ink),
              ),
            ),
            const SizedBox(height: 20),
            const Text('¡Enviada a revisión!', style: AppText.h2, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text(
              'Un moderador la revisará pronto. Te avisaremos cuando sea visible.',
              style: AppText.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            AgroButton(
              label: 'Ver mi publicación',
              icon: Icons.visibility_rounded,
              onTap: () => Navigator.of(context).pop('view'),
            ),
            if (widget.canFeature) ...[
              const SizedBox(height: 10),
              AgroButton(
                label: 'Destacarla (desde \$20 al día)',
                icon: Icons.star_rounded,
                tone: ButtonTone.lime,
                onTap: () => Navigator.of(context).pop('feature'),
              ),
            ],
            const SizedBox(height: 10),
            AgroButton(
              label: 'Listo',
              tone: ButtonTone.light,
              onTap: () => Navigator.of(context).pop('done'),
            ),
          ],
        ),
      ),
    );
  }
}
