import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'team_logic.dart';

final _employeesProvider = StreamProvider<List<Employee>>(
  (ref) => ref.watch(databaseProvider).watchEmployees(),
);

final _currentMonthAttendanceProvider = StreamProvider<List<AttendanceData>>(
  (ref) {
    final now = DateTime.now();
    return ref
        .watch(databaseProvider)
        .watchAttendanceForMonth(formatMonthKey(now.year, now.month));
  },
);

final _prevMonthAttendanceProvider = StreamProvider<List<AttendanceData>>(
  (ref) {
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1);
    return ref
        .watch(databaseProvider)
        .watchAttendanceForMonth(formatMonthKey(prev.year, prev.month));
  },
);

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeesAsync = ref.watch(_employeesProvider);
    final curAtt = ref.watch(_currentMonthAttendanceProvider).valueOrNull ??
        const <AttendanceData>[];
    final prevAtt = ref.watch(_prevMonthAttendanceProvider).valueOrNull ??
        const <AttendanceData>[];

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Team',
              trailing: CircleIconButton(
                icon: Icons.person_add_alt_1_rounded,
                tooltip: 'Add employee',
                onPressed: () => _showEmployeeSheet(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TileCard(
                      onTap: () => context.push('/team/attendance'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: const Row(
                        children: [
                          Icon(Icons.fact_check_outlined, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text('Attendance',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TileCard(
                      onTap: () => context.push('/team/payroll'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: const Row(
                        children: [
                          Icon(Icons.payments_outlined, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text('Payroll',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: employeesAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load team',
                  message: 'Please close and reopen the app.',
                ),
                data: (list) => list.isEmpty
                    ? EmptyState(
                        title: 'No staff added yet',
                        message:
                            'Add your team members to track attendance and run payroll.',
                        actionLabel: 'Add employee',
                        onAction: () => _showEmployeeSheet(context),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final e = list[i];
                          final myCur = curAtt
                              .where((a) => a.employeeId == e.id)
                              .toList();
                          final myPrev = prevAtt
                              .where((a) => a.employeeId == e.id)
                              .toList();
                          final pct = calculateAttendancePct(myCur);
                          final delta = myPrev.isEmpty
                              ? (pct - 100.0)
                              : (pct - calculateAttendancePct(myPrev));
                          return _EmployeeTile(
                            row: EmployeeActivityRow(
                              employee: e,
                              attendancePct: pct,
                              deltaPct: delta,
                            ),
                            onTap: () =>
                                _showEmployeeSheet(context, existing: e),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmployeeTile extends StatelessWidget {
  const _EmployeeTile({required this.row, required this.onTap});
  final EmployeeActivityRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = row.employee;
    final delta = row.deltaPct ?? 0;
    final up = delta >= 0;
    final deltaText = delta == 0
        ? '0%'
        : '${up ? '+' : ''}${delta.round()}%';

    return TileCard(
      onTap: onTap,
      child: Row(
        children: [
          Avatar(name: e.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  e.jobTitle ?? Money.format(e.monthlySalaryMinor),
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Text(
            '${row.attendancePct.round()}%',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(width: 6),
          Text(
            deltaText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: up ? AppColors.positive : AppColors.negative,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showEmployeeSheet(BuildContext context, {Employee? existing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EmployeeSheet(existing: existing),
  );
}

class _EmployeeSheet extends ConsumerStatefulWidget {
  const _EmployeeSheet({this.existing});
  final Employee? existing;

  @override
  ConsumerState<_EmployeeSheet> createState() => _EmployeeSheetState();
}

class _EmployeeSheetState extends ConsumerState<_EmployeeSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _job;
  late final TextEditingController _phone;
  late final TextEditingController _salary;
  late bool _active;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _job = TextEditingController(text: e?.jobTitle ?? '');
    _phone = TextEditingController(text: e?.phone ?? '');
    _salary = TextEditingController(
      text: e == null
          ? ''
          : (e.monthlySalaryMinor / 100).toStringAsFixed(2),
    );
    _active = e?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _job.dispose();
    _phone.dispose();
    _salary.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final salaryMinor = Money.parseMinor(_salary.text)!;
    setState(() => _saving = true);
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final db = ref.read(databaseProvider);
    final e = widget.existing;
    if (e == null) {
      await db.addEmployee(
        name: _name.text.trim(),
        jobTitle: clean(_job),
        phone: clean(_phone),
        monthlySalaryMinor: salaryMinor,
      );
    } else {
      await db.updateEmployee(
        id: e.id,
        name: _name.text.trim(),
        jobTitle: clean(_job),
        phone: clean(_phone),
        monthlySalaryMinor: salaryMinor,
        isActive: _active,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;
    final editing = widget.existing != null;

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
                editing ? 'Edit employee' : 'New employee',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _job,
                textCapitalization: TextCapitalization.words,
                decoration:
                    const InputDecoration(labelText: 'Job title (optional)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Phone (optional)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _salary,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monthly salary'),
                validator: (v) {
                  final m = Money.parseMinor(v ?? '');
                  return (m == null || m < 0) ? 'Enter a valid salary' : null;
                },
              ),
              if (editing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active employee'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(editing ? 'Save changes' : 'Save employee'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
