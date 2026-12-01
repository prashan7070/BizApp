import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../analytics/analytics_logic.dart';

class SaleCostLine {
  const SaleCostLine({
    required this.orderStatus,
    required this.createdAt,
    required this.qty,
    required this.unitCostMinor,
  });

  final SalesStatus orderStatus;
  final DateTime createdAt;
  final int qty;
  final int unitCostMinor;
}

class CategoryTotal {
  const CategoryTotal(this.category, this.amountMinor);
  final String category;
  final int amountMinor;
}

class ProfitAndLossReport {
  const ProfitAndLossReport({
    required this.revenueMinor,
    required this.cogsMinor,
    required this.expensesByCategory,
    required this.totalExpensesMinor,
  });

  final int revenueMinor;
  final int cogsMinor;
  final List<CategoryTotal> expensesByCategory;
  final int totalExpensesMinor;

  int get grossProfitMinor => revenueMinor - cogsMinor;
  int get netProfitMinor => grossProfitMinor - totalExpensesMinor;
  double get marginPct =>
      revenueMinor == 0 ? 0.0 : (netProfitMinor * 100 / revenueMinor);
}

class WeeklyExpenseBar {
  const WeeklyExpenseBar(this.label, this.amountMinor);
  final String label;
  final int amountMinor;
}

ProfitAndLossReport buildProfitAndLoss({
  required Period period,
  required List<SalesOrder> orders,
  required List<SaleCostLine> saleItems,
  required List<Expense> expenses,
  required DateTime now,
}) {
  final (start, _) = period.windows(now);

  var revenue = 0;
  for (final o in orders) {
    if (o.status == SalesStatus.cancelled) continue;
    if (!o.createdAt.isBefore(start)) {
      revenue += o.totalMinor;
    }
  }

  var cogs = 0;
  for (final line in saleItems) {
    if (line.orderStatus == SalesStatus.cancelled) continue;
    if (!line.createdAt.isBefore(start)) {
      cogs += line.unitCostMinor * line.qty;
    }
  }

  final byCategory = <String, int>{};
  var totalExpenses = 0;
  for (final e in expenses) {
    if (!e.spentAt.isBefore(start)) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amountMinor;
      totalExpenses += e.amountMinor;
    }
  }

  final categories = [
    for (final entry in byCategory.entries)
      CategoryTotal(entry.key, entry.value),
  ]..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));

  return ProfitAndLossReport(
    revenueMinor: revenue,
    cogsMinor: cogs,
    expensesByCategory: categories,
    totalExpensesMinor: totalExpenses,
  );
}

List<WeeklyExpenseBar> buildMonthlyExpenseBars(
  int year,
  int month,
  List<Expense> expenses,
) {
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final weekCount = (daysInMonth / 7).ceil();
  final totals = List<int>.filled(weekCount, 0);

  for (final e in expenses) {
    if (e.spentAt.year == year && e.spentAt.month == month) {
      final weekIndex = ((e.spentAt.day - 1) ~/ 7).clamp(0, weekCount - 1);
      totals[weekIndex] += e.amountMinor;
    }
  }

  return [
    for (var i = 0; i < weekCount; i++) WeeklyExpenseBar('W${i + 1}', totals[i]),
  ];
}
