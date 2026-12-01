import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/database/tables.dart';
import 'package:bizapp/features/team/team_logic.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  group('Team & Payroll', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('prorates absent and half days and applies bonus/deductions', () {
      final emp = Employee(
        id: 1,
        name: 'Kasun',
        jobTitle: 'Sales',
        phone: null,
        monthlySalaryMinor: 300000, // 3,000.00 in a 30-day month = 100.00/day
        isActive: true,
        joinedAt: DateTime(2026, 1, 1),
      );
      final records = [
        const AttendanceData(
          id: 1,
          employeeId: 1,
          date: '2026-04-01',
          status: AttendanceStatus.absent,
          note: null,
        ),
        const AttendanceData(
          id: 2,
          employeeId: 1,
          date: '2026-04-02',
          status: AttendanceStatus.halfDay,
          note: null,
        ),
        const AttendanceData(
          id: 3,
          employeeId: 1,
          date: '2026-04-03',
          status: AttendanceStatus.present,
          note: null,
        ),
      ];

      // April has 30 days. 1.5 absent days = 15000 prorated deduction.
      final line = buildPayrollPreviewLine(
        employee: emp,
        year: 2026,
        month: 4,
        monthAttendance: records,
        extraDeductionsMinor: 5000,
        bonusMinor: 10000,
      );

      expect(line.absentDays, 1);
      expect(line.halfDays, 1);
      expect(line.proratedDeductionMinor, 15000);
      expect(line.totalDeductionsMinor, 20000);
      expect(line.netMinor, 290000);
    });

    test('runPayroll records Salaries expense and rejects running same month twice',
        () async {
      final empId = await db.addEmployee(
        name: 'Amali',
        jobTitle: 'Manager',
        monthlySalaryMinor: 500000,
      );
      final emp = await (db.select(db.employees)
            ..where((e) => e.id.equals(empId)))
          .getSingle();

      final line = buildPayrollPreviewLine(
        employee: emp,
        year: 2026,
        month: 4,
        monthAttendance: const [],
      );

      await db.runPayroll(monthKey: '2026-04', lines: [line]);

      final runs = await db.watchPayrollForMonth('2026-04').first;
      expect(runs, hasLength(1));
      expect(runs.single.netMinor, 500000);

      final salaries = await (db.select(db.expenses)
            ..where((e) => e.category.equals('Salaries')))
          .get();
      expect(salaries, hasLength(1));
      expect(salaries.single.amountMinor, 500000);

      await expectLater(
        db.runPayroll(monthKey: '2026-04', lines: [line]),
        throwsA(isA<PayrollAlreadyRunException>()),
      );

      final stillSalaries = await (db.select(db.expenses)
            ..where((e) => e.category.equals('Salaries')))
          .get();
      expect(stillSalaries, hasLength(1));
    });
  });

  test('v3 to v4 migration keeps existing employees and adds attendance/payroll',
      () async {
    final raw = sql.sqlite3.openInMemory();
    raw.execute('''
      CREATE TABLE employees (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        job_title TEXT NULL,
        phone TEXT NULL,
        monthly_salary_minor INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        joined_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      CREATE TABLE audit_logs (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER)),
        user_id INTEGER NULL,
        action TEXT NOT NULL,
        entity TEXT NOT NULL,
        entity_id INTEGER NULL,
        detail TEXT NULL
      );
      INSERT INTO employees (id, name, job_title, monthly_salary_minor)
        VALUES (1, 'Legacy Staff', 'Cashier', 400000);
      PRAGMA user_version = 3;
    ''');

    final db = AppDatabase.forTesting(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final staff = await db.select(db.employees).get();
    expect(staff, hasLength(1));
    expect(staff.single.name, 'Legacy Staff');

    await db.markAttendance(
      employeeId: 1,
      date: '2026-04-01',
      status: AttendanceStatus.present,
    );
    final att = await db.select(db.attendance).get();
    expect(att, hasLength(1));

    final runs = await db.select(db.payrollRuns).get();
    expect(runs, isEmpty);
  });
}
