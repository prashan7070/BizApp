import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/database/tables.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  group('Sales payments & cancellation', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('recordSalePayment allows partial payments and rejects overpayment',
        () async {
      final prodId = await db.addProduct(
        sku: 'S-1',
        name: 'Soap',
        costMinor: 100,
        priceMinor: 250,
        openingStock: 10,
      );
      final prod = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();

      final orderId = await db.createSale(
        lines: [SaleLine(prod, 4)], // total = 1000
        paidMinor: 400,
      );

      await db.recordSalePayment(
        orderId: orderId,
        amountMinor: 300,
        method: PaymentMethod.cash,
      );

      var order = await (db.select(db.salesOrders)
            ..where((o) => o.id.equals(orderId)))
          .getSingle();
      expect(order.paidMinor, 700);
      expect(order.status, SalesStatus.confirmed);

      await expectLater(
        db.recordSalePayment(
          orderId: orderId,
          amountMinor: 400, // exceeds remaining 300
          method: PaymentMethod.card,
        ),
        throwsA(isA<SaleOverpaymentException>()),
      );

      await db.recordSalePayment(
        orderId: orderId,
        amountMinor: 300,
        method: PaymentMethod.bankTransfer,
      );

      order = await (db.select(db.salesOrders)
            ..where((o) => o.id.equals(orderId)))
          .getSingle();
      expect(order.paidMinor, 1000);
      expect(order.status, SalesStatus.completed);
    });

    test('cancelSale returns stock, logs movement, and rejects twice',
        () async {
      final prodId = await db.addProduct(
        sku: 'C-1',
        name: 'Coffee',
        costMinor: 400,
        priceMinor: 700,
        openingStock: 10,
      );
      final prod = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();

      final orderId = await db.createSale(
        lines: [SaleLine(prod, 3)],
        paidMinor: 2100,
      );

      var afterSale = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();
      expect(afterSale.stockQty, 7);

      await db.cancelSale(orderId);

      final afterCancel = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();
      expect(afterCancel.stockQty, 10);

      final movements = await (db.select(db.stockMovements)
            ..where((m) => m.productId.equals(prodId)))
          .get();
      final returns =
          movements.where((m) => m.reason == StockReason.returned).toList();
      expect(returns, hasLength(1));
      expect(returns.single.delta, 3);

      await expectLater(
        db.cancelSale(orderId),
        throwsA(isA<SaleAlreadyCancelledException>()),
      );
    });
  });

  test('v4 to v5 migration keeps data and seeds business_settings', () async {
    final raw = sql.sqlite3.openInMemory();
    raw.execute('''
      CREATE TABLE customers (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NULL,
        email TEXT NULL,
        address TEXT NULL,
        credit_limit_minor INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      INSERT INTO customers (id, name) VALUES (1, 'Legacy Customer');
      PRAGMA user_version = 4;
    ''');

    final db = AppDatabase.forTesting(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final custs = await db.select(db.customers).get();
    expect(custs, hasLength(1));
    expect(custs.single.name, 'Legacy Customer');

    final biz = await db.getBusinessSettings();
    expect(biz, isNotNull);
    expect(biz!.businessName, 'My Business');
    expect(biz.currencySymbol, 'Rs');
  });
}
