import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import 'tables.dart';

part 'app_database.g.dart';

class InsufficientStockException implements Exception {
  InsufficientStockException(this.productName);
  final String productName;
  @override
  String toString() => 'Not enough stock for $productName';
}

class SaleLine {
  const SaleLine(this.product, this.qty);
  final Product product;
  final int qty;
}

class SaleRow {
  const SaleRow(this.order, this.customer);
  final SalesOrder order;
  final Customer? customer;
  String get customerName => customer?.name ?? 'Walk-in customer';
}

class CustomerBalance {
  const CustomerBalance({
    required this.customer,
    required this.dueMinor,
    required this.orderCount,
  });
  final Customer customer;
  final int dueMinor;
  final int orderCount;
}

@DriftDatabase(tables: [
  Users,
  Customers,
  Suppliers,
  Employees,
  Products,
  StockMovements,
  SalesOrders,
  SalesOrderItems,
  Payments,
  PurchaseOrders,
  PurchaseOrderItems,
  SupplierPayments,
  Expenses,
  AuditLogs,
])
class AppDatabase extends _$AppDatabase {
  /// [hexKey] is a 64-character hex string (256-bit key) kept in the
  /// device's secure keystore. Without it the database file is unreadable.
  AppDatabase(String hexKey) : super(_openEncrypted(hexKey));

  /// For unit tests (unencrypted, in memory).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(purchaseOrders, purchaseOrders.paidMinor);
            await m.createTable(supplierPayments);
            await m.createIndex(idxPurchaseSupplier);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  // -------------------------------------------------------------------------
  // Audit
  // -------------------------------------------------------------------------
  Future<void> audit(String action, String entity, int? entityId,
      {String? detail}) {
    return into(auditLogs).insert(AuditLogsCompanion.insert(
      action: action,
      entity: entity,
      entityId: Value(entityId),
      detail: Value(detail),
    ));
  }

  // -------------------------------------------------------------------------
  // Products & stock
  // -------------------------------------------------------------------------
  Stream<List<Product>> watchProducts({String query = ''}) {
    final q = select(products)
      ..where((p) {
        final Expression<bool> match = query.trim().isEmpty
            ? const Constant(true)
            : (p.name.like('%${query.trim()}%') |
                p.sku.like('%${query.trim()}%'));
        return p.isArchived.equals(false) & match;
      })
      ..orderBy([(p) => OrderingTerm.asc(p.name)]);
    return q.watch();
  }

  Stream<List<Product>> watchLowStock({int limit = 5}) {
    final q = select(products)
      ..where((p) =>
          p.isArchived.equals(false) & p.stockQty.isSmallerOrEqual(p.reorderLevel))
      ..orderBy([(p) => OrderingTerm.asc(p.stockQty)])
      ..limit(limit);
    return q.watch();
  }

  Future<int> addProduct({
    required String sku,
    required String name,
    String? category,
    required int costMinor,
    required int priceMinor,
    int openingStock = 0,
    int reorderLevel = 5,
  }) {
    return transaction(() async {
      final id = await into(products).insert(ProductsCompanion.insert(
        sku: sku,
        name: name,
        category: Value(category),
        costMinor: costMinor,
        priceMinor: priceMinor,
        stockQty: Value(openingStock),
        reorderLevel: Value(reorderLevel),
      ));
      if (openingStock > 0) {
        await into(stockMovements).insert(StockMovementsCompanion.insert(
          productId: id,
          delta: openingStock,
          reason: StockReason.opening,
        ));
      }
      await audit('product.create', 'product', id, detail: name);
      return id;
    });
  }

  /// Adds (positive) or removes (negative) stock. Never lets stock go below 0.
  Future<void> adjustStock(Product product, int delta, {String? note}) {
    return transaction(() async {
      final changed = await customUpdate(
        'UPDATE products SET stock_qty = stock_qty + ? '
        'WHERE id = ? AND stock_qty + ? >= 0',
        variables: [
          Variable.withInt(delta),
          Variable.withInt(product.id),
          Variable.withInt(delta),
        ],
        updates: {products},
      );
      if (changed == 0) throw InsufficientStockException(product.name);
      await into(stockMovements).insert(StockMovementsCompanion.insert(
        productId: product.id,
        delta: delta,
        reason: StockReason.adjustment,
        note: Value(note),
      ));
      await audit('stock.adjust', 'product', product.id, detail: '$delta');
    });
  }

  // -------------------------------------------------------------------------
  // Customers
  // -------------------------------------------------------------------------
  Stream<List<Customer>> watchCustomers() {
    return (select(customers)
          ..where((c) => c.isArchived.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  Stream<List<CustomerBalance>> watchCustomerBalances() {
    return customSelect(
      'SELECT c.id AS id, '
      "COALESCE(SUM(CASE WHEN o.status != 'cancelled' "
      'THEN o.total_minor - o.paid_minor ELSE 0 END), 0) AS due, '
      'COUNT(o.id) AS orders '
      'FROM customers c '
      'LEFT JOIN sales_orders o ON o.customer_id = c.id '
      'WHERE c.is_archived = 0 '
      'GROUP BY c.id',
      readsFrom: {customers, salesOrders},
    ).watch().asyncMap((rows) async {
      final all = await (select(customers)
            ..where((c) => c.isArchived.equals(false))
            ..orderBy([(c) => OrderingTerm.asc(c.name)]))
          .get();
      final byId = {for (final c in all) c.id: c};
      final out = <CustomerBalance>[];
      for (final r in rows) {
        final c = byId[r.read<int>('id')];
        if (c == null) continue;
        out.add(CustomerBalance(
          customer: c,
          dueMinor: r.read<int>('due'),
          orderCount: r.read<int>('orders'),
        ));
      }
      out.sort((a, b) => a.customer.name
          .toLowerCase()
          .compareTo(b.customer.name.toLowerCase()));
      return out;
    });
  }

  Future<int> addCustomer({
    required String name,
    String? phone,
    String? email,
    String? address,
  }) async {
    final id = await into(customers).insert(CustomersCompanion.insert(
      name: name,
      phone: Value(phone),
      email: Value(email),
      address: Value(address),
    ));
    await audit('customer.create', 'customer', id, detail: name);
    return id;
  }

  // -------------------------------------------------------------------------
  // Sales
  // -------------------------------------------------------------------------
  Stream<List<SaleRow>> watchSales({int limit = 200, bool onlyUnpaid = false}) {
    final q = select(salesOrders).join([
      leftOuterJoin(customers, customers.id.equalsExp(salesOrders.customerId)),
    ])
      ..where(onlyUnpaid
          ? salesOrders.paidMinor.isSmallerThan(salesOrders.totalMinor) &
              salesOrders.status.equalsValue(SalesStatus.cancelled).not()
          : const Constant(true))
      ..orderBy([OrderingTerm.desc(salesOrders.createdAt)])
      ..limit(limit);
    return q.watch().map((rows) => rows
        .map((r) => SaleRow(r.readTable(salesOrders), r.readTableOrNull(customers)))
        .toList());
  }

  /// Non-cancelled orders since [since]; used by dashboards and analytics.
  Stream<List<SalesOrder>> watchOrdersSince(DateTime since) {
    return (select(salesOrders)
          ..where((o) =>
              o.createdAt.isBiggerOrEqualValue(since) &
              o.status.equalsValue(SalesStatus.cancelled).not()))
        .watch();
  }

  Future<String> _nextNumber(String prefix, String table) async {
    final row = await customSelect('SELECT COUNT(*) AS c FROM $table').getSingle();
    final next = row.read<int>('c') + 1;
    return '$prefix-${next.toString().padLeft(5, '0')}';
  }

  /// Creates a sale, deducts stock and writes the audit trail in ONE
  /// transaction: either everything is saved or nothing is.
  Future<int> createSale({
    int? customerId,
    required List<SaleLine> lines,
    required int paidMinor,
    DateTime? dueDate,
  }) {
    assert(lines.isNotEmpty);
    return transaction(() async {
      final total =
          lines.fold<int>(0, (s, l) => s + l.product.priceMinor * l.qty);
      final number = await _nextNumber('SO', 'sales_orders');

      final orderId = await into(salesOrders).insert(SalesOrdersCompanion.insert(
        number: number,
        customerId: Value(customerId),
        status: SalesStatus.confirmed,
        totalMinor: total,
        paidMinor: Value(paidMinor),
        dueDate: Value(dueDate),
      ));

      for (final line in lines) {
        final changed = await customUpdate(
          'UPDATE products SET stock_qty = stock_qty - ? '
          'WHERE id = ? AND stock_qty >= ?',
          variables: [
            Variable.withInt(line.qty),
            Variable.withInt(line.product.id),
            Variable.withInt(line.qty),
          ],
          updates: {products},
        );
        if (changed == 0) throw InsufficientStockException(line.product.name);

        await into(salesOrderItems).insert(SalesOrderItemsCompanion.insert(
          orderId: orderId,
          productId: line.product.id,
          qty: line.qty,
          unitPriceMinor: line.product.priceMinor,
          unitCostMinor: line.product.costMinor,
        ));
        await into(stockMovements).insert(StockMovementsCompanion.insert(
          productId: line.product.id,
          delta: -line.qty,
          reason: StockReason.sale,
          refId: Value(orderId),
        ));
      }

      if (paidMinor > 0) {
        await into(payments).insert(PaymentsCompanion.insert(
          orderId: Value(orderId),
          amountMinor: paidMinor,
          method: PaymentMethod.cash,
        ));
      }
      await audit('sale.create', 'sales_order', orderId, detail: number);
      return orderId;
    });
  }
}

QueryExecutor _openEncrypted(String hexKey) {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'bizapp.sqlite'));
    return NativeDatabase.createInBackground(
      file,
      isolateSetup: () async {
        await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
        open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
      },
      setup: (rawDb) {
        assert(_hasCipher(rawDb), 'SQLCipher is not available');
        rawDb.execute("PRAGMA key = \"x'$hexKey'\";");
      },
    );
  });
}

bool _hasCipher(Database db) => db.select('PRAGMA cipher_version;').isNotEmpty;
