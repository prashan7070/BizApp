import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'finance_logic.dart';

final _selectedMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

final _monthExpensesProvider = StreamProvider<List<Expense>>((ref) {
  final month = ref.watch(_selectedMonthProvider);
  return ref
      .watch(databaseProvider)
      .watchExpensesForMonth(month.year, month.month);
});

final _expenseCategoriesProvider = StreamProvider<List<ExpenseCategory>>(
  (ref) => ref.watch(databaseProvider).watchExpenseCategories(),
);

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(_selectedMonthProvider);
    final expensesAsync = ref.watch(_monthExpensesProvider);

    void shiftMonth(int delta) {
      ref.read(_selectedMonthProvider.notifier).state =
          DateTime(month.year, month.month + delta);
    }

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Expenses',
              trailing: CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add expense',
                onPressed: () => _openExpenseSheet(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Previous month',
                    onPressed: () => shiftMonth(-1),
                  ),
                  Text(
                    DateFormat('MMMM yyyy').format(month),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  CircleIconButton(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Next month',
                    onPressed: () => shiftMonth(1),
                  ),
                ],
              ),
            ),
            Expanded(
              child: expensesAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load expenses',
                  message: 'Please close and reopen the app.',
                ),
                data: (list) {
                  final total =
                      list.fold<int>(0, (sum, e) => sum + e.amountMinor);
                  final bars = buildMonthlyExpenseBars(
                      month.year, month.month, list);

                  // Group expenses by calendar day (already sorted desc).
                  final grouped = <DateTime, List<Expense>>{};
                  for (final e in list) {
                    final day =
                        DateTime(e.spentAt.year, e.spentAt.month, e.spentAt.day);
                    grouped.putIfAbsent(day, () => []).add(e);
                  }
                  final days = grouped.keys.toList()
                    ..sort((a, b) => b.compareTo(a));

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    children: [
                      _ExpensesChartCard(totalMinor: total, bars: bars),
                      if (list.isEmpty) ...[
                        const SizedBox(height: 20),
                        EmptyState(
                          title: 'No expenses this month',
                          message:
                              'Record rent, bills or supplies to track your costs.',
                          actionLabel: 'Add expense',
                          onAction: () => _openExpenseSheet(context),
                        ),
                      ] else ...[
                        for (final day in days) ...[
                          SectionHeader(
                              title: DateFormat('EEE, MMM d').format(day)),
                          for (final e in grouped[day]!)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _ExpenseTile(
                                expense: e,
                                onTap: () =>
                                    _openExpenseSheet(context, existing: e),
                                onDelete: () =>
                                    _confirmDelete(context, ref, e),
                              ),
                            ),
                        ],
                      ],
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

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Expense e) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(
          'Remove "${e.category} (${Money.format(e.amountMinor)})" from your records?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.negative,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      final authed = await requireAuth(
        context,
        ref,
        'Confirm to delete ${e.category}',
      );
      if (!authed) return;
      await ref.read(databaseProvider).deleteExpense(
            e.id,
            detail: '${e.category}:${e.amountMinor}',
          );
    }
  }
}

class _ExpensesChartCard extends StatelessWidget {
  const _ExpensesChartCard({required this.totalMinor, required this.bars});
  final int totalMinor;
  final List<WeeklyExpenseBar> bars;

  @override
  Widget build(BuildContext context) {
    final maxV = bars.fold<int>(
        0, (m, b) => b.amountMinor > m ? b.amountMinor : m);
    final peak = bars.indexWhere((b) => b.amountMinor == maxV && maxV > 0);

    return DarkCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Month total',
              style: TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            Money.format(totalMinor),
            style: AppTypography.number(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            child: maxV == 0
                ? const Center(
                    child: Text('No expenses recorded this month',
                        style: TextStyle(color: Colors.white54)),
                  )
                : BarChart(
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
                            reservedSize: 24,
                            getTitlesWidget: (v, _) => Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                bars[v.toInt()].label,
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 11),
                              ),
                            ),
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < bars.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: bars[i].amountMinor.toDouble(),
                                width: 26,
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
        ],
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.onTap,
    required this.onDelete,
  });

  final Expense expense;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (expense.paidTo != null && expense.paidTo!.isNotEmpty) expense.paidTo!,
      if (expense.note != null && expense.note!.isNotEmpty) expense.note!,
    ].join('  •  ');

    return TileCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.category,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                if (details.isNotEmpty)
                  Text(details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          Text(
            Money.format(expense.amountMinor),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded,
                size: 20, color: AppColors.muted),
            tooltip: 'Delete expense',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

Future<void> _openExpenseSheet(BuildContext context, {Expense? existing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ExpenseSheet(existing: existing),
  );
}

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({this.existing});
  final Expense? existing;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _paidTo;
  late final TextEditingController _note;
  late String _category;
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null ? '' : (e.amountMinor / 100).toStringAsFixed(2),
    );
    _paidTo = TextEditingController(text: e?.paidTo ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _category = e?.category ?? AppDatabase.defaultExpenseCategories.first;
    _date = e?.spentAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _amount.dispose();
    _paidTo.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final minor = Money.parseMinor(_amount.text)!;
    setState(() => _saving = true);
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final db = ref.read(databaseProvider);
    final e = widget.existing;
    if (e == null) {
      await db.addExpense(
        category: _category,
        amountMinor: minor,
        paidTo: clean(_paidTo),
        note: clean(_note),
        spentAt: _date,
      );
    } else {
      await db.updateExpense(
        id: e.id,
        category: _category,
        amountMinor: minor,
        paidTo: clean(_paidTo),
        note: clean(_note),
        spentAt: _date,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(_expenseCategoriesProvider);
    final categoryNames = catsAsync.valueOrNull?.map((c) => c.name).toList() ??
        AppDatabase.defaultExpenseCategories;
    if (!categoryNames.contains(_category)) {
      categoryNames.add(_category);
    }

    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null ? 'New expense' : 'Edit expense',
                style: AppTypography.heading(
                    fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount'),
                validator: (v) {
                  final minor = Money.parseMinor(v ?? '');
                  return (minor == null || minor <= 0)
                      ? 'Enter an amount above 0'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final name in categoryNames)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _paidTo,
                textCapitalization: TextCapitalization.words,
                decoration:
                    const InputDecoration(labelText: 'Paid to (optional)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _pickDate,
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.tile,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.event_rounded,
                          size: 18, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Text(
                        DateFormat('MMM d, yyyy').format(_date),
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.existing == null
                    ? 'Save expense'
                    : 'Save changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
