import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/pill_tabs.dart';
import '../analytics/analytics_logic.dart';
import 'finance_logic.dart';

final _pnlOrdersProvider = StreamProvider<List<SalesOrder>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(databaseProvider)
      .watchOrdersSince(DateTime(now.year - 1));
});

final _pnlCostLinesProvider = StreamProvider<List<SaleCostLine>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(databaseProvider)
      .watchSaleCostLinesSince(DateTime(now.year - 1));
});

final _pnlExpensesProvider = StreamProvider<List<Expense>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(databaseProvider)
      .watchExpensesSince(DateTime(now.year - 1));
});

final _pnlReportProvider =
    Provider.family<AsyncValue<ProfitAndLossReport>, Period>((ref, period) {
  final orders = ref.watch(_pnlOrdersProvider);
  final costLines = ref.watch(_pnlCostLinesProvider);
  final expenses = ref.watch(_pnlExpensesProvider);

  if (orders.isLoading || costLines.isLoading || expenses.isLoading) {
    return const AsyncValue.loading();
  }
  if (orders.hasError) {
    return AsyncValue.error(orders.error!, orders.stackTrace!);
  }
  if (costLines.hasError) {
    return AsyncValue.error(costLines.error!, costLines.stackTrace!);
  }
  if (expenses.hasError) {
    return AsyncValue.error(expenses.error!, expenses.stackTrace!);
  }

  return AsyncValue.data(
    buildProfitAndLoss(
      period: period,
      orders: orders.value ?? const [],
      saleItems: costLines.value ?? const [],
      expenses: expenses.value ?? const [],
      now: DateTime.now(),
    ),
  );
});

class ProfitLossScreen extends ConsumerWidget {
  const ProfitLossScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider);
    final reportAsync = ref.watch(_pnlReportProvider(period));

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Profit & loss'),
            Expanded(
              child: reportAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load profit & loss',
                  message: 'Please close and reopen the app.',
                ),
                data: (report) {
                  final profitable = report.netProfitMinor >= 0;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                    children: [
                      DarkCard(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PillTabs(
                              onDark: true,
                              labels: [for (final p in Period.values) p.label],
                              index: period.index,
                              onChanged: (i) => ref
                                  .read(periodProvider.notifier)
                                  .state = Period.values[i],
                            ),
                            const SizedBox(height: 18),
                            const Text('Net profit',
                                style: TextStyle(
                                    color: Colors.white60, fontSize: 12)),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      Money.format(report.netProfitMinor),
                                      style: AppTypography.number(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${report.marginPct.toStringAsFixed(1)}% margin',
                                  style: TextStyle(
                                    color: profitable
                                        ? AppColors.lime
                                        : AppColors.negative,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                _HeroStat(
                                  label: 'Revenue',
                                  value: Money.format(report.revenueMinor,
                                      compact: true),
                                ),
                                const SizedBox(width: 12),
                                _HeroStat(
                                  label: 'Cost of goods',
                                  value: Money.format(report.cogsMinor,
                                      compact: true),
                                ),
                                const SizedBox(width: 12),
                                _HeroStat(
                                  label: 'Expenses',
                                  value: Money.format(report.totalExpensesMinor,
                                      compact: true),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SectionHeader(title: 'Summary'),
                      _LineTile(
                        label: 'Revenue',
                        value: Money.format(report.revenueMinor),
                        color: AppColors.positive,
                      ),
                      const SizedBox(height: 8),
                      _LineTile(
                        label: 'Cost of goods sold',
                        value: '- ${Money.format(report.cogsMinor)}',
                      ),
                      const SizedBox(height: 8),
                      _LineTile(
                        label: 'Gross profit',
                        value: Money.format(report.grossProfitMinor),
                        bold: true,
                      ),
                      const SizedBox(height: 8),
                      _LineTile(
                        label: 'Operating expenses',
                        value: '- ${Money.format(report.totalExpensesMinor)}',
                      ),
                      const SizedBox(height: 8),
                      _LineTile(
                        label: 'Net profit',
                        value: Money.format(report.netProfitMinor),
                        color: profitable
                            ? AppColors.positive
                            : AppColors.negative,
                        bold: true,
                      ),
                      const SectionHeader(title: 'Expenses by category'),
                      if (report.expensesByCategory.isEmpty)
                        const EmptyState(
                          title: 'No expenses in this period',
                          message:
                              'Add expenses in the Expenses module to see them broken down here.',
                        )
                      else
                        for (final c in report.expensesByCategory)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _LineTile(
                              label: c.category,
                              value: Money.format(c.amountMinor),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return TileCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
