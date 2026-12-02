import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/pill_tabs.dart';
import 'analytics_logic.dart';

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider);
    final summary = ref.watch(summaryProvider(period));
    final customers = ref.watch(_topCustomersProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          const ScreenHeader(title: 'Analytics'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: summary.when(
              loading: () => const SizedBox(
                  height: 320, child: Center(child: CircularProgressIndicator())),
              error: (e, _) => const EmptyState(
                  title: 'Couldn\'t load your numbers',
                  message: 'Pull down to try again.'),
              data: (s) => _ChartCard(
                summary: s,
                period: period,
                onPeriod: (i) =>
                    ref.read(periodProvider.notifier).state = Period.values[i],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: TileCard(
              onTap: () => context.push('/profit-loss'),
              child: const Row(
                children: [
                  Icon(Icons.assessment_rounded, size: 22),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Profit & loss',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text('Revenue, cost of goods & net margin',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: SectionHeader(title: 'Top customers'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: customers.when(
              loading: () => const SizedBox(height: 80),
              error: (_, __) => const SizedBox.shrink(),
              data: (list) => list.isEmpty
                  ? const EmptyState(
                      title: 'No sales yet',
                      message: 'Record your first sale and it will show up here.')
                  : Column(
                      children: [
                        for (final c in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TileCard(
                              child: Row(
                                children: [
                                  Avatar(name: c.customer.name),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(c.customer.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text('${c.orderCount} orders',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted)),
                                      ],
                                    ),
                                  ),
                                  Text(Money.format(c.spentMinor, compact: true),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopCustomer {
  const _TopCustomer(this.customer, this.spentMinor, this.orderCount);
  final Customer customer;
  final int spentMinor;
  final int orderCount;
}

final _topCustomersProvider = StreamProvider<List<_TopCustomer>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchCustomerBalances().asyncMap((balances) async {
    final rows = await db
        .customSelect(
          'SELECT customer_id AS cid, SUM(total_minor) AS spent '
          "FROM sales_orders WHERE status != 'cancelled' "
          'AND customer_id IS NOT NULL GROUP BY customer_id '
          'ORDER BY spent DESC LIMIT 5',
          readsFrom: {db.salesOrders},
        )
        .get();
    final byId = {for (final b in balances) b.customer.id: b};
    return [
      for (final r in rows)
        if (byId[r.read<int>('cid')] != null)
          _TopCustomer(byId[r.read<int>('cid')]!.customer, r.read<int>('spent'),
              byId[r.read<int>('cid')]!.orderCount),
    ];
  });
});

class _ChartCard extends StatefulWidget {
  const _ChartCard({
    required this.summary,
    required this.period,
    required this.onPeriod,
  });

  final Summary summary;
  final Period period;
  final ValueChanged<int> onPeriod;

  @override
  State<_ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<_ChartCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_played) {
      _played = true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _anim.value = 1.0;
      } else {
        _anim.forward();
      }
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  double _barFactor(int i, int total) {
    if (_anim.value >= 1.0 || total <= 1) return _anim.value;
    // 30 ms stagger across 500 ms total
    final start = ((i * 0.06).clamp(0.0, 0.45));
    final t = ((_anim.value - start) / (1.0 - start)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final period = widget.period;
    final delta = summary.revenueDeltaPct;
    final maxV = summary.bars.fold<int>(0, (m, b) => b.valueMinor > m ? b.valueMinor : m);
    final peak = summary.bars.indexWhere((b) => b.valueMinor == maxV && maxV > 0);

    return DarkCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PillTabs(
            onDark: true,
            labels: [for (final p in Period.values) p.label],
            index: period.index,
            onChanged: widget.onPeriod,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(Money.format(summary.revenueMinor),
                      style: AppTypography.number(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              if (delta != null)
                Text(
                  '${deltaLabel(delta)} ${delta >= 0 ? '↗' : '↘'}',
                  style: TextStyle(
                      color: delta >= 0 ? AppColors.lime : AppColors.negative,
                      fontSize: 13),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: maxV == 0
                ? const Center(
                    child: Text('No sales in this period yet',
                        style: TextStyle(color: Colors.white54)))
                : AnimatedBuilder(
                    animation: _anim,
                    builder: (_, __) => BarChart(
                      BarChartData(
                        maxY: maxV * 1.25,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          leftTitles: const AxisTitles(),
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(summary.bars[v.toInt()].label,
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 11)),
                              ),
                            ),
                          ),
                        ),
                        barTouchData: BarTouchData(
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipColor: (_) => Colors.white,
                            getTooltipItem: (g, _, rod, __) => BarTooltipItem(
                              Money.format(rod.toY.round(), compact: true),
                              const TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < summary.bars.length; i++)
                            BarChartGroupData(
                              x: i,
                              showingTooltipIndicators:
                                  (i == peak && _anim.value >= 0.95) ? [0] : [],
                              barRods: [
                                BarChartRodData(
                                  toY: summary.bars[i].valueMinor.toDouble() *
                                      _barFactor(i, summary.bars.length),
                                  width: summary.bars.length > 8 ? 12 : 28,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6)),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      i == peak
                                          ? AppColors.lime
                                          : AppColors.limeDeep,
                                      AppColors.ink,
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
