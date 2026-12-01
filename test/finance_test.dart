import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/database/tables.dart';
import 'package:bizapp/features/analytics/analytics_logic.dart';
import 'package:bizapp/features/finance/finance_logic.dart';
import 'package:bizapp/features/purchases/purchases_logic.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  group('Finance & P&L', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('P&L uses saved sale cost (not current cost) and excludes cancelled',
        () async {
      final prodId = await db.addProduct(
        sku: 'TEA-1',
        name: 'Tea',
        costMinor: 500,
        priceMinor: 1000,
        openingStock: 10,
      );
      final prod = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();

      // Sale 1: 2 units @ price 1000, cost 500 -> rev 2000, cogs 1000
      await db.createSale(
        lines: [SaleLine(prod, 2)],
        paidMinor: 2000,
      );

      // Update product cost to 900 via receiving a PO
      final supId = await db.addSupplier(name: 'Tea Supplier');
      final poId = await db.createPurchaseOrder(
        supplierId: supId,
        lines: [PurchaseLine(product: prod, qty: 5, unitCostMinor: 900)],
      );
      await db.receivePurchaseOrder(poId);

      // Add a cancelled order that must be excluded
      final now = DateTime.now();
      final cancelledOrders = [
        SalesOrder(
          id: 999,
          number: 'SO-99999',
          customerId: null,
          status: SalesStatus.cancelled,
          totalMinor: 5000,
          paidMinor: 0,
          dueDate: null,
          notes: null,
          createdBy: null,
          createdAt: now,
        ),
      ];

      await db.addExpense(category: 'Rent', amountMinor: 300, spentAt: now);

      final orders = await db.select(db.salesOrders).get();
      final costLines = await db
          .watchSaleCostLinesSince(now.subtract(const Duration(days: 1)))
          .first;
      final expenses = await db.select(db.expenses).get();

      final report = buildProfitAndLoss(
        period: Period.today,
        orders: [...orders, ...cancelledOrders],
        saleItems: [
          ...costLines,
          SaleCostLine(
            orderStatus: SalesStatus.cancelled,
            createdAt: now,
            qty: 5,
            unitCostMinor: 500,
          ),
        ],
        expenses: expenses,
        now: now,
      );

      expect(report.revenueMinor, 2000);
      expect(report.cogsMinor, 1000); // uses saved 500, not updated 900
      expect(report.grossProfitMinor, 1000);
      expect(report.totalExpensesMinor, 300);
      expect(report.netProfitMinor, 700);
      expect(report.marginPct, closeTo(35.0, 0.01));
    });

    test('buildMonthlyExpenseBars groups expenses into weeks', () {
      final list = [
        Expense(
          id: 1,
          category: 'Rent',
          amountMinor: 1000,
          paidTo: null,
          note: null,
          spentAt: DateTime(2026, 3, 2),
        ),
        Expense(
          id: 2,
          category: 'Utilities',
          amountMinor: 500,
          paidTo: null,
          note: null,
          spentAt: DateTime(2026, 3, 10),
        ),
      ];
      final bars = buildMonthlyExpenseBars(2026, 3, list);
      expect(bars.length, 5);
      expect(bars[0].amountMinor, 1000);
      expect(bars[1].amountMinor, 500);
      expect(bars[2].amountMinor, 0);
    });
  });

  test('v2 to v3 migration keeps existing expenses and seeds categories',
      () async {
    final raw = sql.sqlite3.openInMemory();
    raw.execute('''
      CREATE TABLE suppliers (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NULL,
        email TEXT NULL,
        address TEXT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      CREATE TABLE purchase_orders (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        number TEXT NOT NULL UNIQUE,
        supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
        status TEXT NOT NULL,
        total_minor INTEGER NOT NULL,
        paid_minor INTEGER NOT NULL DEFAULT 0,
        expected_date INTEGER NULL,
        created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      CREATE TABLE expenses (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount_minor INTEGER NOT NULL,
        paid_to TEXT NULL,
        note TEXT NULL,
        spent_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      INSERT INTO expenses (id, category, amount_minor, paid_to)
        VALUES (1, 'Rent', 250000, 'Landlord');
      PRAGMA user_version = 2;
    ''');

    final db = AppDatabase.forTesting(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final existingExpenses = await db.select(db.expenses).get();
    expect(existingExpenses, hasLength(1));
    expect(existingExpenses.single.category, 'Rent');
    expect(existingExpenses.single.amountMinor, 250000);

    final cats = await db.select(db.expenseCategories).get();
    expect(cats.map((c) => c.name), containsAll(AppDatabase.defaultExpenseCategories));
  });
}
