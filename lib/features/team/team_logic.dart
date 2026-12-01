import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';

class PayrollAlreadyRunException implements Exception {
  PayrollAlreadyRunException(this.month);
  final String month;
  @override
  String toString() => 'Payroll for $month has already been run.';
}

String formatDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String formatMonthKey(int year, int month) =>
    '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

class EmployeeActivityRow {
  const EmployeeActivityRow({
    required this.employee,
    required this.attendancePct,
    required this.deltaPct,
  });

  final Employee employee;
  final double attendancePct;
  final double? deltaPct;
}

class PayrollPreviewLine {
  const PayrollPreviewLine({
    required this.employee,
    required this.baseMinor,
    required this.absentDays,
    required this.halfDays,
    required this.proratedDeductionMinor,
    required this.extraDeductionsMinor,
    required this.bonusMinor,
    required this.netMinor,
  });

  final Employee employee;
  final int baseMinor;
  final int absentDays;
  final int halfDays;
  final int proratedDeductionMinor;
  final int extraDeductionsMinor;
  final int bonusMinor;
  final int netMinor;

  int get totalDeductionsMinor => proratedDeductionMinor + extraDeductionsMinor;
}

/// Calculates attendance % from marked records:
/// present/leave = 1.0, halfDay = 0.5, absent = 0.0.
double calculateAttendancePct(List<AttendanceData> records) {
  if (records.isEmpty) return 100.0;
  var score = 0.0;
  for (final r in records) {
    score += switch (r.status) {
      AttendanceStatus.present || AttendanceStatus.leave => 1.0,
      AttendanceStatus.halfDay => 0.5,
      AttendanceStatus.absent => 0.0,
    };
  }
  return (score * 100 / records.length).clamp(0.0, 100.0);
}

/// Computes prorated net pay for one employee in [year]/[month].
PayrollPreviewLine buildPayrollPreviewLine({
  required Employee employee,
  required int year,
  required int month,
  required List<AttendanceData> monthAttendance,
  int extraDeductionsMinor = 0,
  int bonusMinor = 0,
}) {
  final daysInMonth = DateTime(year, month + 1, 0).day;
  var absentDays = 0;
  var halfDays = 0;
  for (final r in monthAttendance) {
    if (r.status == AttendanceStatus.absent) absentDays++;
    if (r.status == AttendanceStatus.halfDay) halfDays++;
  }
  final absentEquivalent = absentDays + (halfDays * 0.5);
  final base = employee.monthlySalaryMinor;
  final prorated = ((base * absentEquivalent) / daysInMonth).round();
  final rawNet = base - prorated - extraDeductionsMinor + bonusMinor;
  final net = rawNet < 0 ? 0 : rawNet;

  return PayrollPreviewLine(
    employee: employee,
    baseMinor: base,
    absentDays: absentDays,
    halfDays: halfDays,
    proratedDeductionMinor: prorated,
    extraDeductionsMinor: extraDeductionsMinor,
    bonusMinor: bonusMinor,
    netMinor: net,
  );
}
