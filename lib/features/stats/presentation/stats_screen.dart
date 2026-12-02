import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/layout/responsive.dart';
import '../../../shared/widgets/agro_widgets.dart';
import '../../../shared/widgets/motion.dart';
import '../data/stats_repository.dart';

const _monthNames = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];

String _shortMonth(String ym) {
  final m = int.tryParse(ym.split('-').last) ?? 1;
  return _monthNames[(m - 1).clamp(0, 11)];
}

String _longMonth(String ym) {
  final parts = ym.split('-');
  return '${_shortMonth(ym)} ${parts.first}';
}

/// Tablero de estadísticas del perfil: ingresos y ventas por mes, compras, categorías,
/// estado de las ventas y las publicaciones que mejor funcionan.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  int _months = 6;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(statsDashboardProvider(_months));
    final pad = pagePadding(context);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(statsDashboardProvider(_months).future),
          child: ListView(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, 40),
            children: [
              Row(
                children: [
                  CircleIconButton(icon: Icons.arrow_back_rounded, onTap: () => context.pop()),
                  const SizedBox(width: 14),
                  const Expanded(child: Text('Estadísticas', style: AppText.h1)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  AgroChip(label: '6 meses', selected: _months == 6, dense: true, onTap: () => setState(() => _months = 6)),
                  const SizedBox(width: 8),
                  AgroChip(label: '12 meses', selected: _months == 12, dense: true, onTap: () => setState(() => _months = 12)),
                ],
              ),
              const SizedBox(height: 16),
              ...data.when(
                skipLoadingOnReload: true,
                loading: () => const [
                  Skeleton(height: 190, radius: 18),
                  SizedBox(height: 14),
                  Skeleton(height: 240, radius: 18),
                ],
                error: (e, _) => const [
                  EmptyState(
                    icon: Icons.wifi_off_rounded,
                    title: 'No se pudieron cargar',
                    message: 'Revisa tu conexión y desliza hacia abajo para intentar de nuevo.',
                  ),
                ],
                data: (d) => d.isEmpty
                    ? [
                        EmptyState(
                          icon: Icons.insights_rounded,
                          title: 'Aún no hay datos',
                          message: 'Cuando publiques, vendas o compres, aquí verás tus números mes a mes.',
                          action: AgroButton(label: 'Publicar algo', expand: false, onTap: () => context.push('/create')),
                        ),
                      ]
                    : _content(context, d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, StatsDashboard d) {
    final thisMonth = d.num('revenue_this_month');
    final lastMonth = d.num('revenue_last_month');
    String? delta;
    bool up = true;
    if (lastMonth > 0) {
      final pct = (thisMonth - lastMonth) / lastMonth * 100;
      up = pct >= 0;
      delta = '${up ? '▲' : '▼'} ${pct.abs().toStringAsFixed(0)}% vs. mes pasado';
    } else if (thisMonth > 0) {
      delta = 'Primer mes con ventas';
    }
    final rating = d.maybe('rating');
    final conversion = d.maybe('conversion');

    final kpis = <_Kpi>[
      _Kpi('Ingresos totales', formatMoney(d.num('revenue_total')), Icons.payments_outlined, accent: true),
      _Kpi('Este mes', formatMoney(thisMonth), Icons.calendar_month_outlined, note: delta, noteGood: up),
      _Kpi('Ventas completadas', '${d.count('sales_completed')}', Icons.storefront_outlined),
      _Kpi('Ticket promedio', formatMoney(d.num('avg_ticket')), Icons.receipt_long_outlined),
      _Kpi('Compras', '${d.count('purchases_completed')}', Icons.shopping_bag_outlined, note: 'Gastado: ${formatMoney(d.num('spent_total'))}'),
      _Kpi(
        'Calificación',
        rating == null ? '–' : '★ ${rating.toStringAsFixed(1)}',
        Icons.star_outline_rounded,
        note: '${d.count('reviews_count')} reseñas',
      ),
      _Kpi(
        'Publicaciones activas',
        '${d.count('listings_active')}',
        Icons.inventory_2_outlined,
        note: 'de ${d.count('listings_total')} en total',
      ),
      _Kpi('Favoritos recibidos', '${d.count('favorites_received')}', Icons.favorite_border_rounded),
      _Kpi('Conversaciones', '${d.count('conversations_received')}', Icons.chat_bubble_outline_rounded),
      _Kpi(
        'Conversión',
        conversion == null ? '–' : '${conversion.toStringAsFixed(conversion < 10 ? 1 : 0)}%',
        Icons.trending_up_rounded,
        note: 'chats que terminan en venta',
      ),
    ];

    final wide = isWide(context);
    return [
      LayoutBuilder(
        builder: (context, box) {
          final cols = wide ? 5 : 2;
          const gap = 10.0;
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final k in kpis) SizedBox(width: w, child: _KpiTile(k))],
          );
        },
      ),
      const SizedBox(height: 16),
      _MonthlyCard(monthly: d.monthly),
      const SizedBox(height: 16),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _StatusCard(status: d.status)),
            const SizedBox(width: 16),
            Expanded(child: _CategoryCard(items: d.byCategory)),
          ],
        )
      else ...[
        _StatusCard(status: d.status),
        const SizedBox(height: 16),
        _CategoryCard(items: d.byCategory),
      ],
      const SizedBox(height: 16),
      _PurchasesCard(monthly: d.monthly),
      const SizedBox(height: 16),
      _TopListingsCard(items: d.topListings),
    ];
  }
}

class _Kpi {
  const _Kpi(this.label, this.value, this.icon, {this.note, this.noteGood = true, this.accent = false});
  final String label;
  final String value;
  final IconData icon;
  final String? note;
  final bool noteGood;
  final bool accent;
}

class _KpiTile extends StatelessWidget {
  const _KpiTile(this.k);
  final _Kpi k;

  @override
  Widget build(BuildContext context) {
    final isDelta = k.note != null && (k.note!.startsWith('▲') || k.note!.startsWith('▼'));
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: k.accent ? AppColors.forest.withValues(alpha: 0.22) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.accent ? AppColors.forest : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(k.icon, size: 16, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(k.label, style: AppText.muted.copyWith(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(k.value, style: AppText.h2.copyWith(fontSize: 22)),
          ),
          if (k.note != null) ...[
            const SizedBox(height: 2),
            Text(
              k.note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.muted.copyWith(
                fontSize: 11.5,
                color: isDelta ? (k.noteGood ? AppColors.success : AppColors.danger) : AppColors.muted,
                fontWeight: isDelta ? FontWeight.w700 : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, this.subtitle, this.trailing, required this.child});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.h3),
                    if (subtitle != null) Text(subtitle!, style: AppText.muted.copyWith(fontSize: 12.5)),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Barras verticales por mes; tocar una barra muestra su valor arriba.
class _Bars extends StatefulWidget {
  const _Bars({required this.labels, required this.values, required this.color, required this.caption});
  final List<String> labels;
  final List<double> values;
  final Color color;

  /// Texto de la barra elegida (índice) para mostrar arriba de la gráfica.
  final String Function(int i) caption;

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  late int _sel = widget.values.length - 1;

  @override
  void didUpdateWidget(_Bars old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length) _sel = widget.values.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final maxV = widget.values.fold<double>(0, (m, v) => v > m ? v : m);
    const h = 150.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.caption(_sel.clamp(0, widget.values.length - 1)), style: AppText.bodyStrong),
        const SizedBox(height: 10),
        SizedBox(
          height: h + 22,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < widget.values.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _sel = i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          height: maxV == 0 ? 3 : (widget.values[i] / maxV * h).clamp(3, h),
                          decoration: BoxDecoration(
                            color: i == _sel ? widget.color : widget.color.withValues(alpha: 0.35),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.labels[i],
                          style: AppText.muted.copyWith(
                            fontSize: 10.5,
                            color: i == _sel ? AppColors.text : AppColors.muted,
                            fontWeight: i == _sel ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MonthlyCard extends StatefulWidget {
  const _MonthlyCard({required this.monthly});
  final List<MonthStat> monthly;

  @override
  State<_MonthlyCard> createState() => _MonthlyCardState();
}

class _MonthlyCardState extends State<_MonthlyCard> {
  bool _revenue = true;

  @override
  Widget build(BuildContext context) {
    final m = widget.monthly;
    return _Card(
      title: _revenue ? 'Ingresos por mes' : 'Ventas por mes',
      subtitle: 'Ventas completadas, por mes de entrega',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AgroChip(label: '\$', selected: _revenue, dense: true, onTap: () => setState(() => _revenue = true)),
          const SizedBox(width: 6),
          AgroChip(label: '#', selected: !_revenue, dense: true, onTap: () => setState(() => _revenue = false)),
        ],
      ),
      child: _Bars(
        labels: [for (final x in m) _shortMonth(x.month)],
        values: [for (final x in m) _revenue ? x.revenue : x.sales.toDouble()],
        color: AppColors.forest,
        caption: (i) {
          final x = m[i];
          return '${_longMonth(x.month)}: ${formatMoney(x.revenue)} · ${x.sales} ${x.sales == 1 ? 'venta' : 'ventas'}';
        },
      ),
    );
  }
}

class _PurchasesCard extends StatelessWidget {
  const _PurchasesCard({required this.monthly});
  final List<MonthStat> monthly;

  @override
  Widget build(BuildContext context) {
    if (monthly.every((x) => x.purchases == 0)) return const SizedBox.shrink();
    return _Card(
      title: 'Compras por mes',
      subtitle: 'Lo que gastaste en compras completadas',
      child: _Bars(
        labels: [for (final x in monthly) _shortMonth(x.month)],
        values: [for (final x in monthly) x.spent],
        color: AppColors.honey,
        caption: (i) {
          final x = monthly[i];
          return '${_longMonth(x.month)}: ${formatMoney(x.spent)} · ${x.purchases} ${x.purchases == 1 ? 'compra' : 'compras'}';
        },
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});
  final Map<String, int> status;

  @override
  Widget build(BuildContext context) {
    final parts = [
      ('Completadas', status['completed'] ?? 0, AppColors.success),
      ('En proceso', status['in_progress'] ?? 0, AppColors.sky),
      ('En disputa', status['disputed'] ?? 0, AppColors.honey),
      ('Canceladas', status['cancelled'] ?? 0, AppColors.danger),
    ];
    final total = parts.fold<int>(0, (s, p) => s + p.$2);
    return _Card(
      title: 'Estado de tus ventas',
      subtitle: total == 0 ? 'Aún no tienes ventas' : '$total ${total == 1 ? 'operación' : 'operaciones'} como vendedor',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 14,
              child: total == 0
                  ? Container(color: AppColors.line)
                  : Row(
                      children: [
                        for (final p in parts)
                          if (p.$2 > 0) Expanded(flex: p.$2, child: Container(color: p.$3)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (final p in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: p.$3, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text('${p.$1}: ', style: AppText.muted.copyWith(fontSize: 12.5)),
                    Text('${p.$2}', style: AppText.bodyStrong.copyWith(fontSize: 13)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.items});
  final List<CategoryStat> items;

  @override
  Widget build(BuildContext context) {
    final maxV = items.fold<double>(0, (m, c) => c.revenue > m ? c.revenue : m);
    return _Card(
      title: 'Ventas por categoría',
      subtitle: 'Ingresos de ventas completadas',
      child: items.isEmpty
          ? Text('Cuando completes ventas verás aquí qué sección te deja más.', style: AppText.muted.copyWith(fontSize: 13))
          : Column(
              children: [
                for (final c in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(c.name, style: AppText.bodyStrong.copyWith(fontSize: 13.5))),
                            Text(formatMoney(c.revenue), style: AppText.bodyStrong.copyWith(fontSize: 13.5)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        LayoutBuilder(
                          builder: (context, box) => Stack(
                            children: [
                              Container(
                                height: 8,
                                decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(4)),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                height: 8,
                                width: maxV == 0 ? 0 : box.maxWidth * (c.revenue / maxV),
                                decoration: BoxDecoration(
                                  color: paletteFor(c.slug).strong,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${c.sales} ${c.sales == 1 ? 'venta' : 'ventas'}',
                          style: AppText.muted.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _TopListingsCard extends StatelessWidget {
  const _TopListingsCard({required this.items});
  final List<ListingStat> items;

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Tus publicaciones con mejor desempeño',
      subtitle: 'Por ingresos, conversaciones y favoritos',
      child: items.isEmpty
          ? Text('Aún ninguna publicación tiene ventas, chats ni favoritos.', style: AppText.muted.copyWith(fontSize: 13))
          : Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push('/listing/${items[i].id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i == 0 ? AppColors.lime : AppColors.line,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${i + 1}',
                              style: AppText.bodyStrong.copyWith(fontSize: 13, color: i == 0 ? AppColors.ink : AppColors.text),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(items[i].title, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 2),
                                Text(
                                  '${formatMoney(items[i].revenue)} · ${items[i].sales} ventas · '
                                  '${items[i].conversations} chats · ${items[i].favorites} favoritos',
                                  style: AppText.muted.copyWith(fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
