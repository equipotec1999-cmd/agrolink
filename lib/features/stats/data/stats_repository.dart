import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/application/auth_controller.dart';

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

class MonthStat {
  const MonthStat({required this.month, required this.sales, required this.revenue, required this.purchases, required this.spent});
  final String month; // "2026-11"
  final int sales;
  final double revenue;
  final int purchases;
  final double spent;

  factory MonthStat.fromJson(Map<String, dynamic> j) => MonthStat(
        month: '${j['month']}',
        sales: _i(j['sales']),
        revenue: _d(j['revenue']),
        purchases: _i(j['purchases']),
        spent: _d(j['spent']),
      );
}

class CategoryStat {
  const CategoryStat({required this.slug, required this.name, required this.sales, required this.revenue});
  final String slug;
  final String name;
  final int sales;
  final double revenue;
}

class ListingStat {
  const ListingStat({
    required this.id,
    required this.title,
    required this.sales,
    required this.revenue,
    required this.favorites,
    required this.conversations,
  });
  final String id;
  final String title;
  final int sales;
  final double revenue;
  final int favorites;
  final int conversations;
}

class StatsDashboard {
  const StatsDashboard({
    required this.summary,
    required this.monthly,
    required this.status,
    required this.byCategory,
    required this.topListings,
  });

  final Map<String, dynamic> summary;
  final List<MonthStat> monthly;
  final Map<String, int> status;
  final List<CategoryStat> byCategory;
  final List<ListingStat> topListings;

  double num(String k) => _d(summary[k]);
  int count(String k) => _i(summary[k]);
  double? maybe(String k) => summary[k] == null ? null : _d(summary[k]);

  bool get isEmpty =>
      count('sales_completed') == 0 &&
      count('purchases_completed') == 0 &&
      count('listings_total') == 0 &&
      status.values.every((v) => v == 0);

  factory StatsDashboard.fromJson(Map<String, dynamic> d) {
    final st = d['sales_status'] as Map<String, dynamic>? ?? const {};
    return StatsDashboard(
      summary: d['summary'] as Map<String, dynamic>? ?? const {},
      monthly: [for (final m in d['monthly'] as List<dynamic>? ?? const []) MonthStat.fromJson(m as Map<String, dynamic>)],
      status: {for (final e in st.entries) e.key: _i(e.value)},
      byCategory: [
        for (final c in d['by_category'] as List<dynamic>? ?? const [])
          CategoryStat(
            slug: '${(c as Map)['slug']}',
            name: '${c['name']}',
            sales: _i(c['sales']),
            revenue: _d(c['revenue']),
          ),
      ],
      topListings: [
        for (final l in d['top_listings'] as List<dynamic>? ?? const [])
          ListingStat(
            id: '${(l as Map)['id']}',
            title: '${l['title']}',
            sales: _i(l['sales']),
            revenue: _d(l['revenue']),
            favorites: _i(l['favorites']),
            conversations: _i(l['conversations']),
          ),
      ],
    );
  }
}

/// Tablero de estadísticas del usuario; el argumento es cuántos meses mostrar (6 o 12).
final statsDashboardProvider = FutureProvider.autoDispose.family<StatsDashboard, int>((ref, months) async {
  ref.watch(authProvider);
  final r = await ref.watch(apiClientProvider).get('/me/dashboard', query: {'months': '$months'}) as Map<String, dynamic>;
  return StatsDashboard.fromJson(r['data'] as Map<String, dynamic>);
});
