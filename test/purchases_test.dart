import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/database/tables.dart';
import 'package:bizapp/features/purchases/purchases_logic.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  group('Purchases', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('receivePurchaseOrder increases stock, updates cost and rejects twice',
        () async {
      final supId = await db.addSupplier(name: 'Lanka Agro');
      final prodId = await db.addProduct(
        sku: 'RICE-1',
        name: 'Rice',
        costMinor: 1000,
        priceMinor: 1500,
        openingStock: 5,
      );
      final prod = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();

      final poId = await db.createPurchaseOrder(
        supplierId: supId,
        lines: [PurchaseLine(product: prod, qty: 10, unitCostMinor: 1150)],
        status: PurchaseStatus.ordered,
      );

      await db.receivePurchaseOrder(poId);

      final updated = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();
      expect(updated.stockQty, 15);
      expect(updated.costMinor, 1150);

      final movements = await (db.select(db.stockMovements)
            ..where((m) => m.productId.equals(prodId)))
          .get();
      expect(movements.where((m) => m.reason == StockReason.purchase).length, 1);
      expect(
          movements.firstWhere((m) => m.reason == StockReason.purchase).delta,
          10);

      await expectLater(
        db.receivePurchaseOrder(poId),
        throwsA(isA<PurchaseAlreadyReceivedException>()),
      );

      final still = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();
      expect(still.stockQty, 15);
    });

    test('paySupplier records payment and rejects overpayment', () async {
      final supId = await db.addSupplier(name: 'Colombo Pack');
      final prodId = await db.addProduct(
        sku: 'BOX-1',
        name: 'Box',
        costMinor: 500,
        priceMinor: 800,
        openingStock: 2,
      );
      final prod = await (db.select(db.products)
            ..where((p) => p.id.equals(prodId)))
          .getSingle();

      final poId = await db.createPurchaseOrder(
        supplierId: supId,
        lines: [PurchaseLine(product: prod, qty: 4, unitCostMinor: 500)],
      ); // total = 2000

      await db.paySupplier(
        supplierId: supId,
        purchaseOrderId: poId,
        amountMinor: 1200,
        method: PaymentMethod.bankTransfer,
      );

      final po = await (db.select(db.purchaseOrders)
            ..where((o) => o.id.equals(poId)))
          .getSingle();
      expect(po.paidMinor, 1200);

      await expectLater(
        db.paySupplier(
          supplierId: supId,
          purchaseOrderId: poId,
          amountMinor: 900, // exceeds remaining 800
          method: PaymentMethod.cash,
        ),
        throwsA(isA<OverpaymentException>()),
      );

      final poAfter = await (db.select(db.purchaseOrders)
            ..where((o) => o.id.equals(poId)))
          .getSingle();
      expect(poAfter.paidMinor, 1200);
    });
  });

  test('v1 to v2 migration keeps existing data and adds new structures',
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
        expected_date INTEGER NULL,
        created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s', 'now') AS INTEGER))
      );
      INSERT INTO suppliers (id, name) VALUES (1, 'Legacy Supplier');
      INSERT INTO purchase_orders (id, number, supplier_id, status, total_minor)
        VALUES (1, 'PO-00001', 1, 'ordered', 50000);
      PRAGMA user_version = 1;
    ''');

    final db = AppDatabase.forTesting(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final orders = await db.select(db.purchaseOrders).get();
    expect(orders, hasLength(1));
    expect(orders.single.number, 'PO-00001');
    expect(orders.single.totalMinor, 50000);
    expect(orders.single.paidMinor, 0);

    final payments = await db.select(db.supplierPayments).get();
    expect(payments, isEmpty);

    final idx = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='index' AND name='idx_purchase_supplier'",
        )
        .get();
    expect(idx, hasLength(1));
  });
}
