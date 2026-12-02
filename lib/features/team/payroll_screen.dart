import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'team_logic.dart';

final _payrollMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

final _payEmployeesProvider = StreamProvider<List<Employee>>(
  (ref) => ref.watch(databaseProvider).watchEmployees(),
);

final _payAttendanceProvider = StreamProvider<List<AttendanceData>>((ref) {
  final m = ref.watch(_payrollMonthProvider);
  return ref
      .watch(databaseProvider)
      .watchAttendanceForMonth(formatMonthKey(m.year, m.month));
});

final _payRunsProvider = StreamProvider<List<PayrollRun>>((ref) {
  final m = ref.watch(_payrollMonthProvider);
  return ref
      .watch(databaseProvider)
      .watchPayrollForMonth(formatMonthKey(m.year, m.month));
});

class PayrollScreen extends ConsumerStatefulWidget {
  const PayrollScreen({super.key});

  @override
  ConsumerState<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends ConsumerState<PayrollScreen> {
  final Map<int, int> _bonusMinor = {};
  final Map<int, int> _extraDeductionMinor = {};
  bool _running = false;

  Future<void> _runPayroll(
      String monthKey, List<PayrollPreviewLine> lines) async {
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to run payroll for $monthKey',
    );
    if (!authed || !mounted) return;
    setState(() => _running = true);
    try {
      await ref
          .read(databaseProvider)
          .runPayroll(monthKey: monthKey, lines: lines);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Payroll for $monthKey recorded and added to Salaries expenses.'),
        ),
      );
    } on PayrollAlreadyRunException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not run payroll. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _editAdjustments(Employee emp) async {
    final bonusCtrl = TextEditingController(
      text: ((_bonusMinor[emp.id] ?? 0) / 100).toStringAsFixed(2),
    );
    final dedCtrl = TextEditingController(
      text: ((_extraDeductionMinor[emp.id] ?? 0) / 100).toStringAsFixed(2),
    );
    final form = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom +
            MediaQuery.viewInsetsOf(ctx).bottom +
            20;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(emp.name,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: bonusCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Bonus'),
                    validator: (v) =>
                        Money.parseMinor(v ?? '') == null ? 'Invalid amount' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: dedCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Extra deductions'),
                    validator: (v) =>
                        Money.parseMinor(v ?? '') == null ? 'Invalid amount' : null,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () {
                      if (!form.currentState!.validate()) return;
                      setState(() {
                        _bonusMinor[emp.id] = Money.parseMinor(bonusCtrl.text)!;
                        _extraDeductionMinor[emp.id] =
                            Money.parseMinor(dedCtrl.text)!;
                      });
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    bonusCtrl.dispose();
    dedCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(_payrollMonthProvider);
    final monthKey = formatMonthKey(month.year, month.month);
    final staffAsync = ref.watch(_payEmployeesProvider);
    final attList =
        ref.watch(_payAttendanceProvider).valueOrNull ?? const <AttendanceData>[];
    final runsAsync = ref.watch(_payRunsProvider);

    void shiftMonth(int delta) {
      ref.read(_payrollMonthProvider.notifier).state =
          DateTime(month.year, month.month + delta);
    }

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Payroll'),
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
              child: staffAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load payroll',
                  message: 'Please close and reopen the app.',
                ),
                data: (staff) {
                  if (staff.isEmpty) {
                    return EmptyState(
                      title: 'No staff yet',
                      message: 'Add team members first before running payroll.',
                      actionLabel: 'Back to Team',
                      onAction: () => context.pop(),
                    );
                  }

                  final runs = runsAsync.valueOrNull ?? const <PayrollRun>[];
                  final alreadyRun = runs.isNotEmpty;
                  final empById = {for (final e in staff) e.id: e};

                  final lines = [
                    for (final e in staff)
                      buildPayrollPreviewLine(
                        employee: e,
                        year: month.year,
                        month: month.month,
                        monthAttendance:
                            attList.where((a) => a.employeeId == e.id).toList(),
                        extraDeductionsMinor: _extraDeductionMinor[e.id] ?? 0,
                        bonusMinor: _bonusMinor[e.id] ?? 0,
                      ),
                  ];

                  final totalNet = alreadyRun
                      ? runs.fold<int>(0, (s, r) => s + r.netMinor)
                      : lines.fold<int>(0, (s, l) => s + l.netMinor);

                  return Column(
                    children: [
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: alreadyRun ? runs.length : lines.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            if (alreadyRun) {
                              final r = runs[i];
                              final name =
                                  empById[r.employeeId]?.name ?? 'Employee';
                              return TileCard(
                                child: Row(
                                  children: [
                                    Avatar(name: name),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600)),
                                          Text(
                                            'Base ${Money.format(r.baseMinor, compact: true)}  •  Ded ${Money.format(r.deductionsMinor, compact: true)}',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      Money.format(r.netMinor),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.positive,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            final l = lines[i];
                            return TileCard(
                              onTap: () => _editAdjustments(l.employee),
                              child: Row(
                                children: [
                                  Avatar(name: l.employee.name),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(l.employee.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text(
                                          'Base ${Money.format(l.baseMinor, compact: true)}'
                                          '${l.absentDays > 0 || l.halfDays > 0 ? '  •  ${l.absentDays}A/${l.halfDays}H' : ''}'
                                          '${l.bonusMinor > 0 ? '  •  +${Money.format(l.bonusMinor, compact: true)}' : ''}',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    Money.format(l.netMinor),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        decoration: const BoxDecoration(
                          color: AppColors.ink,
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(24)),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    alreadyRun ? 'Paid total' : 'Total payroll',
                                    style:
                                        const TextStyle(color: Colors.white70),
                                  ),
                                  Text(
                                    Money.format(totalNet),
                                    style: AppTypography.number(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (alreadyRun)
                                Container(
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.inkSoft,
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: const Text(
                                    'Payroll already run for this month',
                                    style: TextStyle(
                                      color: AppColors.lime,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              else
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.lime,
                                    foregroundColor: AppColors.ink,
                                  ),
                                  onPressed: _running
                                      ? null
                                      : () => _runPayroll(monthKey, lines),
                                  child: const Text('Run payroll'),
                                ),
                            ],
                          ),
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
