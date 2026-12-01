import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'team_logic.dart';

final _attendanceDateProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

final _attEmployeesProvider = StreamProvider<List<Employee>>(
  (ref) => ref.watch(databaseProvider).watchEmployees(),
);

final _attDayProvider = StreamProvider<List<AttendanceData>>((ref) {
  final day = ref.watch(_attendanceDateProvider);
  return ref
      .watch(databaseProvider)
      .watchAttendanceForDate(formatDateKey(day));
});

final _attMonthProvider = StreamProvider<List<AttendanceData>>((ref) {
  final day = ref.watch(_attendanceDateProvider);
  return ref
      .watch(databaseProvider)
      .watchAttendanceForMonth(formatMonthKey(day.year, day.month));
});

class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(_attendanceDateProvider);
    final staffAsync = ref.watch(_attEmployeesProvider);
    final dayRecords =
        ref.watch(_attDayProvider).valueOrNull ?? const <AttendanceData>[];
    final monthRecords =
        ref.watch(_attMonthProvider).valueOrNull ?? const <AttendanceData>[];

    final byEmp = {for (final r in dayRecords) r.employeeId: r};

    void shiftDay(int delta) {
      ref.read(_attendanceDateProvider.notifier).state =
          day.add(Duration(days: delta));
    }

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Attendance'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Previous day',
                    onPressed: () => shiftDay(-1),
                  ),
                  Text(
                    DateFormat('EEE, MMM d, yyyy').format(day),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  CircleIconButton(
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Next day',
                    onPressed: () => shiftDay(1),
                  ),
                ],
              ),
            ),
            Expanded(
              child: staffAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load attendance',
                  message: 'Please close and reopen the app.',
                ),
                data: (list) => list.isEmpty
                    ? EmptyState(
                        title: 'No staff yet',
                        message:
                            'Add team members first before marking attendance.',
                        actionLabel: 'Add staff',
                        onAction: () => context.pop(),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final e = list[i];
                          final current = byEmp[e.id]?.status;
                          final empMonth = monthRecords
                              .where((r) => r.employeeId == e.id)
                              .toList();
                          return _AttendanceCard(
                            employee: e,
                            current: current,
                            onSelect: (status) =>
                                ref.read(databaseProvider).markAttendance(
                                      employeeId: e.id,
                                      date: formatDateKey(day),
                                      status: status,
                                    ),
                            onMonthView: () => _showMonthSheet(
                              context,
                              employee: e,
                              monthLabel: DateFormat('MMMM yyyy').format(day),
                              records: empMonth,
                            ),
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

  void _showMonthSheet(
    BuildContext context, {
    required Employee employee,
    required String monthLabel,
    required List<AttendanceData> records,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom + 20;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(employee.name,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w600)),
                Text('$monthLabel  •  ${calculateAttendancePct(records).round()}% attendance',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 16),
                if (records.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text('No attendance marked this month yet.',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  )
                else
                  for (final r in records)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TileCard(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(r.date,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            StatusChip(
                              label: _statusLabel(r.status),
                              color: _statusColor(r.status),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({
    required this.employee,
    required this.current,
    required this.onSelect,
    required this.onMonthView,
  });

  final Employee employee;
  final AttendanceStatus? current;
  final ValueChanged<AttendanceStatus> onSelect;
  final VoidCallback onMonthView;

  @override
  Widget build(BuildContext context) {
    return TileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(name: employee.name, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(employee.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (employee.jobTitle != null)
                      Text(employee.jobTitle!,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              TextButton(
                onPressed: onMonthView,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.muted,
                  minimumSize: const Size(48, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                child: const Text('Month', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final status in AttendanceStatus.values)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: status == AttendanceStatus.halfDay ? 0 : 6,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onSelect(status),
                      child: Container(
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: current == status
                              ? AppColors.ink
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: current == status
                                ? AppColors.ink
                                : AppColors.line,
                          ),
                        ),
                        child: Text(
                          _statusLabel(status),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: current == status
                                ? Colors.white
                                : AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _statusLabel(AttendanceStatus s) => switch (s) {
      AttendanceStatus.present => 'Present',
      AttendanceStatus.absent => 'Absent',
      AttendanceStatus.leave => 'Leave',
      AttendanceStatus.halfDay => 'Half-day',
    };

Color _statusColor(AttendanceStatus s) => switch (s) {
      AttendanceStatus.present => AppColors.positive,
      AttendanceStatus.absent => AppColors.negative,
      AttendanceStatus.leave => AppColors.warning,
      AttendanceStatus.halfDay => AppColors.warning,
    };
