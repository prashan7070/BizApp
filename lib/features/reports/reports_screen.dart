import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import '../analytics/analytics_logic.dart';
import '../finance/finance_logic.dart';
import 'pdf_service.dart';

enum ReportKind {
  salesByProduct,
  salesByCustomer,
  stockValuation,
  agedReceivables,
  profitAndLoss,
}

extension ReportKindX on ReportKind {
  String get title => switch (this) {
        ReportKind.salesByProduct => 'Sales by product',
        ReportKind.salesByCustomer => 'Sales by customer',
        ReportKind.stockValuation => 'Stock valuation',
        ReportKind.agedReceivables => 'Aged receivables',
        ReportKind.profitAndLoss => 'Profit & loss',
      };
}

class _ReportData {
  const _ReportData({
    required this.title,
    required this.headers,
    required this.rows,
    required this.summaryLabel,
    required this.summaryValue,
  });

  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final String summaryLabel;
  final String summaryValue;
}

final _reportKindProvider =
    StateProvider<ReportKind>((ref) => ReportKind.salesByProduct);

final _reportDataProvider =
    FutureProvider.family<_ReportData, ReportKind>((ref, kind) async {
  final db = ref.watch(databaseProvider);
  final now = DateTime.now();

  switch (kind) {
    case ReportKind.salesByProduct:
      final rows = await db
          .customSelect(
            'SELECT p.name AS name, SUM(i.qty) AS qty, '
            'SUM(i.qty * i.unit_price_minor) AS rev '
            'FROM sales_order_items i '
            'INNER JOIN sales_orders o ON o.id = i.order_id '
            'INNER JOIN products p ON p.id = i.product_id '
            "WHERE o.status != 'cancelled' "
            'GROUP BY p.id ORDER BY rev DESC',
          )
          .get();
      var total = 0;
      final data = <List<String>>[];
      for (final r in rows) {
        final rev = r.read<int>('rev');
        total += rev;
        data.add([
          r.read<String>('name'),
          '${r.read<int>('qty')}',
          Money.format(rev),
        ]);
      }
      return _ReportData(
        title: kind.title,
        headers: const ['Product', 'Qty', 'Revenue'],
        rows: data,
        summaryLabel: 'Total product sales',
        summaryValue: Money.format(total),
      );

    case ReportKind.salesByCustomer:
      final rows = await db
          .customSelect(
            "SELECT COALESCE(c.name, 'Walk-in customer') AS name, "
            'COUNT(o.id) AS orders, SUM(o.total_minor) AS rev '
            'FROM sales_orders o '
            'LEFT JOIN customers c ON c.id = o.customer_id '
            "WHERE o.status != 'cancelled' "
            'GROUP BY o.customer_id ORDER BY rev DESC',
          )
          .get();
      var total = 0;
      final data = <List<String>>[];
      for (final r in rows) {
        final rev = r.read<int>('rev');
        total += rev;
        data.add([
          r.read<String>('name'),
          '${r.read<int>('orders')}',
          Money.format(rev),
        ]);
      }
      return _ReportData(
        title: kind.title,
        headers: const ['Customer', 'Orders', 'Total'],
        rows: data,
        summaryLabel: 'Total customer sales',
        summaryValue: Money.format(total),
      );

    case ReportKind.stockValuation:
      final prods = await db.watchProducts().first;
      var totalVal = 0;
      final data = <List<String>>[];
      for (final p in prods) {
        final val = p.stockQty * p.costMinor;
        totalVal += val;
        data.add([
          p.name,
          '${p.stockQty}',
          Money.format(p.costMinor),
          Money.format(val),
        ]);
      }
      return _ReportData(
        title: kind.title,
        headers: const ['Product', 'Qty', 'Unit Cost', 'Value'],
        rows: data,
        summaryLabel: 'Total stock valuation',
        summaryValue: Money.format(totalVal),
      );

    case ReportKind.agedReceivables:
      final sales = await db.watchSales(onlyUnpaid: true, limit: 500).first;
      var b0 = 0, b31 = 0, b60 = 0;
      final data = <List<String>>[];
      for (final s in sales) {
        final o = s.order;
        final due = (o.totalMinor - o.paidMinor).clamp(0, o.totalMinor);
        if (due == 0) continue;
        final age = now.difference(o.createdAt).inDays;
        final bucket = age <= 30
            ? '0-30 days'
            : age <= 60
                ? '31-60 days'
                : '60+ days';
        if (age <= 30) {
          b0 += due;
        } else if (age <= 60) {
          b31 += due;
        } else {
          b60 += due;
        }
        data.add([o.number, s.customerName, bucket, Money.format(due)]);
      }
      return _ReportData(
        title: kind.title,
        headers: const ['Invoice', 'Customer', 'Age', 'Due'],
        rows: [
          ['0-30 days', '-', 'Bucket total', Money.format(b0)],
          ['31-60 days', '-', 'Bucket total', Money.format(b31)],
          ['60+ days', '-', 'Bucket total', Money.format(b60)],
          ...data,
        ],
        summaryLabel: 'Total receivable',
        summaryValue: Money.format(b0 + b31 + b60),
      );

    case ReportKind.profitAndLoss:
      final since = DateTime(now.year, now.month);
      final orders = await db.watchOrdersSince(since).first;
      final costLines = await db.watchSaleCostLinesSince(since).first;
      final expenses = await db.watchExpensesSince(since).first;
      final r = buildProfitAndLoss(
        period: Period.month,
        orders: orders,
        saleItems: costLines,
        expenses: expenses,
        now: now,
      );
      return _ReportData(
        title: 'Profit & loss (This month)',
        headers: const ['Line', 'Amount'],
        rows: [
          ['Revenue', Money.format(r.revenueMinor)],
          ['Cost of goods sold', Money.format(r.cogsMinor)],
          ['Gross profit', Money.format(r.grossProfitMinor)],
          ['Operating expenses', Money.format(r.totalExpensesMinor)],
          ['Net profit', Money.format(r.netProfitMinor)],
          ['Margin %', '${r.marginPct.toStringAsFixed(1)}%'],
        ],
        summaryLabel: 'Net profit (this month)',
        summaryValue: Money.format(r.netProfitMinor),
      );
  }
});

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _exportPdf(
      BuildContext context, WidgetRef ref, _ReportData data) async {
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to export ${data.title} PDF',
    );
    if (!authed) return;
    try {
      final biz = await ref.read(databaseProvider).getBusinessSettings();
      final bytes = await PdfService.buildReportPdf(
        title: data.title,
        headers: data.headers,
        rows: data.rows,
        biz: biz,
      );
      await PdfService.sharePdf(
        bytes,
        '${data.title.toLowerCase().replaceAll(' ', '_')}.pdf',
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not export PDF. Please try again.')),
        );
      }
    }
  }

  Future<void> _exportCsv(
      BuildContext context, WidgetRef ref, _ReportData data) async {
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to export ${data.title} CSV',
    );
    if (!authed) return;
    try {
      final csv =
          PdfService.buildReportCsv(headers: data.headers, rows: data.rows);
      await PdfService.shareCsv(
        csv,
        '${data.title.toLowerCase().replaceAll(' ', '_')}.csv',
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not export CSV. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = ref.watch(_reportKindProvider);
    final async = ref.watch(_reportDataProvider(kind));

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Reports'),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: ReportKind.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final k = ReportKind.values[i];
                  final selected = k == kind;
                  return ChoiceChip(
                    label: Text(k.title),
                    selected: selected,
                    selectedColor: AppColors.ink,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppColors.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    backgroundColor: AppColors.tile,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onSelected: (_) =>
                        ref.read(_reportKindProvider.notifier).state = k,
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: async.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load report',
                  message: 'Please close and reopen the app.',
                ),
                data: (data) => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  children: [
                    DarkCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(data.summaryLabel,
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            data.summaryValue,
                            style: AppTypography.number(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _exportPdf(context, ref, data),
                            icon: const Icon(Icons.picture_as_pdf_rounded,
                                size: 18),
                            label: const Text('Export PDF'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _exportCsv(context, ref, data),
                            icon: const Icon(Icons.table_chart_outlined,
                                size: 18),
                            label: const Text('Export CSV'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (data.rows.isEmpty)
                      const EmptyState(
                        title: 'No data for this report',
                        message:
                            'Add sales or products to see figures here.',
                      )
                    else
                      for (final r in data.rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TileCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(r.first,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      if (r.length > 2)
                                        Text(
                                          r.sublist(1, r.length - 1).join('  •  '),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(r.last,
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
      ),
    );
  }
}
