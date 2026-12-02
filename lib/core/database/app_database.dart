import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/utils/money.dart';
import '../../features/finance/finance_logic.dart';
import '../../features/purchases/purchases_logic.dart';
import '../../features/team/team_logic.dart';
import 'tables.dart';

part 'app_database.g.dart';

class InsufficientStockException implements Exception {
  InsufficientStockException(this.productName);
  final String productName;
  @override
  String toString() => 'Not enough stock for $productName';
}

class SaleOverpaymentException implements Exception {
  SaleOverpaymentException(this.remainingMinor);
  final int remainingMinor;
  @override
  String toString() => 'Payment exceeds remaining balance due.';
}

class SaleAlreadyCancelledException implements Exception {
  SaleAlreadyCancelledException(this.orderNumber);
  final String orderNumber;
  @override
  String toString() => 'Invoice $orderNumber is already cancelled.';
}

class SaleItemDetail {
  const SaleItemDetail(this.item, this.product);
  final SalesOrderItem item;
  final Product product;
}

class SaleDetail {
  const SaleDetail({
    required this.order,
    required this.customer,
    required this.items,
    required this.payments,
  });

  final SalesOrder order;
  final Customer? customer;
  final List<SaleItemDetail> items;
  final List<Payment> payments;

  String get customerName => customer?.name ?? 'Walk-in customer';
  int get dueMinor =>
      (order.totalMinor - order.paidMinor).clamp(0, order.totalMinor);
}

class CustomerStatement {
  const CustomerStatement({
    required this.customer,
    required this.orders,
    required this.payments,
    required this.totalOwedMinor,
  });

  final Customer customer;
  final List<SalesOrder> orders;
  final List<Payment> payments;
  final int totalOwedMinor;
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
  ExpenseCategories,
  Expenses,
  Attendance,
  PayrollRuns,
  BusinessSettings,
  AuditLogs,
])
class AppDatabase extends _$AppDatabase {
  /// [hexKey] is a 64-character hex string (256-bit key) kept in the
  /// device's secure keystore. Without it the database file is unreadable.
  AppDatabase(String hexKey, {String fileName = 'bizapp.sqlite'})
      : super(_openEncrypted(hexKey, fileName));

  static String fileNameForAccount(String accountId) =>
      accountId == 'default' ? 'bizapp.sqlite' : 'bizapp_$accountId.sqlite';

  /// For unit tests (unencrypted, in memory).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedDefaultExpenseCategories();
          await _seedDefaultBusinessSettings();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(purchaseOrders, purchaseOrders.paidMinor);
            await m.createTable(supplierPayments);
            await m.createIndex(idxPurchaseSupplier);
          }
          if (from < 3) {
            await m.createTable(expenseCategories);
            await _seedDefaultExpenseCategories();
          }
          if (from < 4) {
            await m.createTable(attendance);
            await m.createTable(payrollRuns);
          }
          if (from < 5) {
            await m.createTable(businessSettings);
            await _seedDefaultBusinessSettings();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  static const defaultExpenseCategories = [
    'Rent',
    'Salaries',
    'Utilities',
    'Transport',
    'Marketing',
    'Maintenance',
    'Other',
  ];

  Future<void> _seedDefaultExpenseCategories() async {
    for (final name in defaultExpenseCategories) {
      await into(expenseCategories).insert(
        ExpenseCategoriesCompanion.insert(name: name),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> _seedDefaultBusinessSettings() async {
    final existing = await (select(businessSettings)..limit(1)).get();
    if (existing.isEmpty) {
      await into(businessSettings).insert(BusinessSettingsCompanion.insert());
    }
  }

  /// Clears all user/business tables in one transaction and re-seeds defaults
  /// so a new account can start brand new after logging out.
  Future<void> resetAllData() async {
    await transaction(() async {
      await delete(auditLogs).go();
      await delete(payrollRuns).go();
      await delete(attendance).go();
      await delete(expenses).go();
      await delete(expenseCategories).go();
      await delete(supplierPayments).go();
      await delete(purchaseOrderItems).go();
      await delete(purchaseOrders).go();
      await delete(payments).go();
      await delete(salesOrderItems).go();
      await delete(salesOrders).go();
      await delete(stockMovements).go();
      await delete(products).go();
      await delete(employees).go();
      await delete(suppliers).go();
      await delete(customers).go();
      await delete(businessSettings).go();
      await _seedDefaultExpenseCategories();
      await _seedDefaultBusinessSettings();
    });
  }

  Stream<BusinessSetting?> watchBusinessSettings() {
    return (select(businessSettings)..limit(1)).watchSingleOrNull();
  }

  Future<BusinessSetting?> getBusinessSettings() {
    return (select(businessSettings)..limit(1)).getSingleOrNull();
  }

  Future<void> saveBusinessSettings({
    required String businessName,
    String? address,
    String? phone,
    String? taxId,
    required String currencySymbol,
  }) {
    return transaction(() async {
      final existing = await getBusinessSettings();
      if (existing == null) {
        await into(businessSettings).insert(BusinessSettingsCompanion.insert(
          businessName: Value(businessName),
          address: Value(address),
          phone: Value(phone),
          taxId: Value(taxId),
          currencySymbol: Value(currencySymbol),
        ));
      } else {
        await (update(businessSettings)
              ..where((b) => b.id.equals(existing.id)))
            .write(BusinessSettingsCompanion(
          businessName: Value(businessName),
          address: Value(address),
          phone: Value(phone),
          taxId: Value(taxId),
          currencySymbol: Value(currencySymbol),
        ));
      }
      Money.symbol = currencySymbol;
      await audit('business.update', 'business_settings', existing?.id,
          detail: businessName);
    });
  }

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

  // -------------------------------------------------------------------------
  // Suppliers & purchasing
  // -------------------------------------------------------------------------
  Stream<List<Supplier>> watchSuppliers({String query = ''}) {
    final trimmed = query.trim();
    final q = select(suppliers)
      ..where((s) {
        final Expression<bool> match = trimmed.isEmpty
            ? const Constant(true)
            : (s.name.like('%$trimmed%') |
                s.phone.like('%$trimmed%') |
                s.email.like('%$trimmed%'));
        return s.isArchived.equals(false) & match;
      })
      ..orderBy([(s) => OrderingTerm.asc(s.name)]);
    return q.watch();
  }

  Stream<List<SupplierBalance>> watchSupplierBalances({String query = ''}) {
    final trimmed = query.trim().toLowerCase();
    return customSelect(
      'SELECT s.id AS id, '
      "COALESCE(SUM(CASE WHEN po.status != 'cancelled' "
      'THEN po.total_minor - po.paid_minor ELSE 0 END), 0) AS due, '
      'COUNT(po.id) AS orders '
      'FROM suppliers s '
      'LEFT JOIN purchase_orders po ON po.supplier_id = s.id '
      'WHERE s.is_archived = 0 '
      'GROUP BY s.id',
      readsFrom: {suppliers, purchaseOrders},
    ).watch().asyncMap((rows) async {
      final all = await (select(suppliers)
            ..where((s) => s.isArchived.equals(false))
            ..orderBy([(s) => OrderingTerm.asc(s.name)]))
          .get();
      final byId = {for (final s in all) s.id: s};
      final out = <SupplierBalance>[];
      for (final r in rows) {
        final s = byId[r.read<int>('id')];
        if (s == null) continue;
        if (trimmed.isNotEmpty) {
          final hay =
              '${s.name} ${s.phone ?? ''} ${s.email ?? ''}'.toLowerCase();
          if (!hay.contains(trimmed)) continue;
        }
        out.add(SupplierBalance(
          supplier: s,
          dueMinor: r.read<int>('due'),
          orderCount: r.read<int>('orders'),
        ));
      }
      out.sort((a, b) => a.supplier.name
          .toLowerCase()
          .compareTo(b.supplier.name.toLowerCase()));
      return out;
    });
  }

  Future<int> addSupplier({
    required String name,
    String? phone,
    String? email,
    String? address,
  }) {
    return transaction(() async {
      final id = await into(suppliers).insert(SuppliersCompanion.insert(
        name: name,
        phone: Value(phone),
        email: Value(email),
        address: Value(address),
      ));
      await audit('supplier.create', 'supplier', id, detail: name);
      return id;
    });
  }

  Future<void> updateSupplier({
    required int id,
    required String name,
    String? phone,
    String? email,
    String? address,
  }) {
    return transaction(() async {
      await (update(suppliers)..where((s) => s.id.equals(id))).write(
        SuppliersCompanion(
          name: Value(name),
          phone: Value(phone),
          email: Value(email),
          address: Value(address),
        ),
      );
      await audit('supplier.update', 'supplier', id, detail: name);
    });
  }

  Stream<List<PurchaseOrderRow>> watchPurchaseOrders({
    PurchaseStatus? status,
    bool onlyUnpaid = false,
  }) {
    final q = select(purchaseOrders).join([
      innerJoin(suppliers, suppliers.id.equalsExp(purchaseOrders.supplierId)),
    ])
      ..where(
        onlyUnpaid
            ? purchaseOrders.paidMinor.isSmallerThan(purchaseOrders.totalMinor) &
                purchaseOrders.status.equalsValue(PurchaseStatus.cancelled).not()
            : (status != null
                ? purchaseOrders.status.equalsValue(status)
                : const Constant(true)),
      )
      ..orderBy([OrderingTerm.desc(purchaseOrders.createdAt)]);

    return q.watch().map((rows) => rows
        .map((r) => PurchaseOrderRow(
            r.readTable(purchaseOrders), r.readTable(suppliers)))
        .toList());
  }

  Stream<PurchaseOrderDetail?> watchPurchaseOrderDetail(int orderId) {
    final orderQuery = (select(purchaseOrders).join([
      innerJoin(suppliers, suppliers.id.equalsExp(purchaseOrders.supplierId)),
    ])..where(purchaseOrders.id.equals(orderId)))
        .watchSingleOrNull();

    return orderQuery.asyncMap((row) async {
      if (row == null) return null;
      final order = row.readTable(purchaseOrders);
      final supplier = row.readTable(suppliers);

      final itemRows = await (select(purchaseOrderItems).join([
        innerJoin(products, products.id.equalsExp(purchaseOrderItems.productId)),
      ])..where(purchaseOrderItems.orderId.equals(orderId)))
          .get();

      final items = itemRows
          .map((r) => PurchaseOrderItemDetail(
              r.readTable(purchaseOrderItems), r.readTable(products)))
          .toList();

      final payRows = await (select(supplierPayments)
            ..where((p) => p.purchaseOrderId.equals(orderId))
            ..orderBy([(p) => OrderingTerm.desc(p.paidAt)]))
          .get();

      return PurchaseOrderDetail(
        order: order,
        supplier: supplier,
        items: items,
        payments: payRows,
      );
    });
  }

  Future<int> createPurchaseOrder({
    required int supplierId,
    required List<PurchaseLine> lines,
    PurchaseStatus status = PurchaseStatus.ordered,
    DateTime? expectedDate,
  }) {
    assert(lines.isNotEmpty);
    assert(status == PurchaseStatus.draft || status == PurchaseStatus.ordered);
    return transaction(() async {
      final total = calculatePurchaseTotalMinor(lines);
      final number = await _nextNumber('PO', 'purchase_orders');
      final orderId =
          await into(purchaseOrders).insert(PurchaseOrdersCompanion.insert(
        number: number,
        supplierId: supplierId,
        status: status,
        totalMinor: total,
        expectedDate: Value(expectedDate),
      ));
      for (final line in lines) {
        await into(purchaseOrderItems).insert(PurchaseOrderItemsCompanion.insert(
          orderId: orderId,
          productId: line.product.id,
          qty: line.qty,
          unitCostMinor: line.unitCostMinor,
        ));
      }
      await audit('purchase.create', 'purchase_order', orderId, detail: number);
      return orderId;
    });
  }

  /// Marks a purchase order received: increments stock, records stock_movements
  /// with reason=purchase, updates product costMinor, and audits in ONE tx.
  Future<void> receivePurchaseOrder(int orderId) {
    return transaction(() async {
      final order = await (select(purchaseOrders)
            ..where((o) => o.id.equals(orderId)))
          .getSingle();
      if (order.status == PurchaseStatus.received) {
        throw PurchaseAlreadyReceivedException(order.number);
      }
      if (order.status == PurchaseStatus.cancelled) {
        throw StateError('Cancelled purchase order cannot be received.');
      }

      final items = await (select(purchaseOrderItems)
            ..where((i) => i.orderId.equals(orderId)))
          .get();

      for (final item in items) {
        await customUpdate(
          'UPDATE products SET stock_qty = stock_qty + ?, cost_minor = ? '
          'WHERE id = ?',
          variables: [
            Variable.withInt(item.qty),
            Variable.withInt(item.unitCostMinor),
            Variable.withInt(item.productId),
          ],
          updates: {products},
        );
        await into(stockMovements).insert(StockMovementsCompanion.insert(
          productId: item.productId,
          delta: item.qty,
          reason: StockReason.purchase,
          refId: Value(orderId),
          note: Value(order.number),
        ));
      }

      await (update(purchaseOrders)..where((o) => o.id.equals(orderId))).write(
        const PurchaseOrdersCompanion(status: Value(PurchaseStatus.received)),
      );
      await audit('purchase.receive', 'purchase_order', orderId,
          detail: order.number);
    });
  }

  /// Records a supplier payment in ONE transaction and rejects overpayments.
  Future<void> paySupplier({
    required int supplierId,
    int? purchaseOrderId,
    required int amountMinor,
    required PaymentMethod method,
    String? note,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'Must be > 0');
    }
    return transaction(() async {
      if (purchaseOrderId != null) {
        final order = await (select(purchaseOrders)
              ..where((o) => o.id.equals(purchaseOrderId)))
            .getSingle();
        if (order.status == PurchaseStatus.cancelled) {
          throw StateError('Cannot pay a cancelled purchase order.');
        }
        final remaining = order.totalMinor - order.paidMinor;
        if (amountMinor > remaining) {
          throw OverpaymentException(remaining);
        }
        await (update(purchaseOrders)
              ..where((o) => o.id.equals(purchaseOrderId)))
            .write(PurchaseOrdersCompanion(
          paidMinor: Value(order.paidMinor + amountMinor),
        ));
      }

      final payId =
          await into(supplierPayments).insert(SupplierPaymentsCompanion.insert(
        supplierId: supplierId,
        purchaseOrderId: Value(purchaseOrderId),
        amountMinor: amountMinor,
        method: method,
        note: Value(note),
      ));
      await audit('supplier.pay', 'supplier_payment', payId,
          detail: '$amountMinor');
    });
  }

  // -------------------------------------------------------------------------
  // Expenses & profit/loss
  // -------------------------------------------------------------------------
  Stream<List<ExpenseCategory>> watchExpenseCategories() {
    return (select(expenseCategories)
          ..where((c) => c.isArchived.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.id)]))
        .watch();
  }

  Stream<List<Expense>> watchExpensesForMonth(int year, int month) {
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1);
    return (select(expenses)
          ..where((e) =>
              e.spentAt.isBiggerOrEqualValue(start) &
              e.spentAt.isSmallerThanValue(end))
          ..orderBy([(e) => OrderingTerm.desc(e.spentAt)]))
        .watch();
  }

  Stream<List<Expense>> watchExpensesSince(DateTime since) {
    return (select(expenses)
          ..where((e) => e.spentAt.isBiggerOrEqualValue(since))
          ..orderBy([(e) => OrderingTerm.desc(e.spentAt)]))
        .watch();
  }

  Future<int> addExpense({
    required String category,
    required int amountMinor,
    String? paidTo,
    String? note,
    DateTime? spentAt,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'Must be > 0');
    }
    return transaction(() async {
      final id = await into(expenses).insert(ExpensesCompanion.insert(
        category: category,
        amountMinor: amountMinor,
        paidTo: Value(paidTo),
        note: Value(note),
        spentAt: spentAt != null ? Value(spentAt) : const Value.absent(),
      ));
      await audit('expense.create', 'expense', id,
          detail: '$category:$amountMinor');
      return id;
    });
  }

  Future<void> updateExpense({
    required int id,
    required String category,
    required int amountMinor,
    String? paidTo,
    String? note,
    required DateTime spentAt,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'Must be > 0');
    }
    return transaction(() async {
      await (update(expenses)..where((e) => e.id.equals(id))).write(
        ExpensesCompanion(
          category: Value(category),
          amountMinor: Value(amountMinor),
          paidTo: Value(paidTo),
          note: Value(note),
          spentAt: Value(spentAt),
        ),
      );
      await audit('expense.update', 'expense', id,
          detail: '$category:$amountMinor');
    });
  }

  Future<void> deleteExpense(int id, {String? detail}) {
    return transaction(() async {
      await (delete(expenses)..where((e) => e.id.equals(id))).go();
      await audit('expense.delete', 'expense', id, detail: detail);
    });
  }

  Stream<List<SaleCostLine>> watchSaleCostLinesSince(DateTime since) {
    final q = select(salesOrderItems).join([
      innerJoin(salesOrders, salesOrders.id.equalsExp(salesOrderItems.orderId)),
    ])
      ..where(salesOrders.createdAt.isBiggerOrEqualValue(since));

    return q.watch().map((rows) {
      return rows.map((r) {
        final order = r.readTable(salesOrders);
        final item = r.readTable(salesOrderItems);
        return SaleCostLine(
          orderStatus: order.status,
          createdAt: order.createdAt,
          qty: item.qty,
          unitCostMinor: item.unitCostMinor,
        );
      }).toList();
    });
  }

  // -------------------------------------------------------------------------
  // Team, attendance & payroll
  // -------------------------------------------------------------------------
  Stream<List<Employee>> watchEmployees({bool includeInactive = false}) {
    final q = select(employees)
      ..where((e) => includeInactive
          ? const Constant(true)
          : e.isActive.equals(true))
      ..orderBy([(e) => OrderingTerm.asc(e.name)]);
    return q.watch();
  }

  Future<int> addEmployee({
    required String name,
    String? jobTitle,
    String? phone,
    required int monthlySalaryMinor,
  }) {
    return transaction(() async {
      final id = await into(employees).insert(EmployeesCompanion.insert(
        name: name,
        jobTitle: Value(jobTitle),
        phone: Value(phone),
        monthlySalaryMinor: Value(monthlySalaryMinor),
      ));
      await audit('employee.create', 'employee', id, detail: name);
      return id;
    });
  }

  Future<void> updateEmployee({
    required int id,
    required String name,
    String? jobTitle,
    String? phone,
    required int monthlySalaryMinor,
    required bool isActive,
  }) {
    return transaction(() async {
      await (update(employees)..where((e) => e.id.equals(id))).write(
        EmployeesCompanion(
          name: Value(name),
          jobTitle: Value(jobTitle),
          phone: Value(phone),
          monthlySalaryMinor: Value(monthlySalaryMinor),
          isActive: Value(isActive),
        ),
      );
      await audit('employee.update', 'employee', id, detail: name);
    });
  }

  Stream<List<AttendanceData>> watchAttendanceForDate(String dateKey) {
    return (select(attendance)..where((a) => a.date.equals(dateKey))).watch();
  }

  Stream<List<AttendanceData>> watchAttendanceForMonth(String monthKey) {
    return (select(attendance)
          ..where((a) => a.date.like('$monthKey-%'))
          ..orderBy([(a) => OrderingTerm.desc(a.date)]))
        .watch();
  }

  Future<void> markAttendance({
    required int employeeId,
    required String date,
    required AttendanceStatus status,
    String? note,
  }) {
    return transaction(() async {
      await into(attendance).insert(
        AttendanceCompanion.insert(
          employeeId: employeeId,
          date: date,
          status: status,
          note: Value(note),
        ),
        onConflict: DoUpdate(
          (_) => AttendanceCompanion(
            status: Value(status),
            note: Value(note),
          ),
          target: [attendance.employeeId, attendance.date],
        ),
      );
      await audit('attendance.mark', 'employee', employeeId,
          detail: '$date:${status.name}');
    });
  }

  Stream<List<PayrollRun>> watchPayrollForMonth(String monthKey) {
    return (select(payrollRuns)..where((p) => p.month.equals(monthKey)))
        .watch();
  }

  /// Runs payroll for [monthKey] in ONE transaction, creating payroll rows
  /// and one "Salaries" expense. Rejects running the same month twice.
  Future<void> runPayroll({
    required String monthKey,
    required List<PayrollPreviewLine> lines,
  }) {
    assert(lines.isNotEmpty);
    return transaction(() async {
      final existing = await (select(payrollRuns)
            ..where((p) => p.month.equals(monthKey))
            ..limit(1))
          .get();
      if (existing.isNotEmpty) {
        throw PayrollAlreadyRunException(monthKey);
      }

      var totalNet = 0;
      for (final line in lines) {
        totalNet += line.netMinor;
        await into(payrollRuns).insert(PayrollRunsCompanion.insert(
          month: monthKey,
          employeeId: line.employee.id,
          baseMinor: line.baseMinor,
          deductionsMinor: Value(line.totalDeductionsMinor),
          bonusMinor: Value(line.bonusMinor),
          netMinor: line.netMinor,
        ));
      }

      if (totalNet > 0) {
        await into(expenses).insert(ExpensesCompanion.insert(
          category: 'Salaries',
          amountMinor: totalNet,
          paidTo: Value('Payroll $monthKey'),
          note: Value('Staff salaries (${lines.length} employees)'),
        ));
      }

      await audit('payroll.run', 'payroll', null,
          detail: '$monthKey:$totalNet');
    });
  }

  // -------------------------------------------------------------------------
  // Invoice detail, payments, cancel sale & customer statement
  // -------------------------------------------------------------------------
  Stream<SaleDetail?> watchSaleDetail(int orderId) {
    final q = (select(salesOrders).join([
      leftOuterJoin(customers, customers.id.equalsExp(salesOrders.customerId)),
    ])..where(salesOrders.id.equals(orderId)))
        .watchSingleOrNull();

    return q.asyncMap((row) async {
      if (row == null) return null;
      final order = row.readTable(salesOrders);
      final customer = row.readTableOrNull(customers);

      final itemRows = await (select(salesOrderItems).join([
        innerJoin(products, products.id.equalsExp(salesOrderItems.productId)),
      ])..where(salesOrderItems.orderId.equals(orderId)))
          .get();

      final items = itemRows
          .map((r) => SaleItemDetail(
              r.readTable(salesOrderItems), r.readTable(products)))
          .toList();

      final payRows = await (select(payments)
            ..where((p) => p.orderId.equals(orderId))
            ..orderBy([(p) => OrderingTerm.desc(p.receivedAt)]))
          .get();

      return SaleDetail(
        order: order,
        customer: customer,
        items: items,
        payments: payRows,
      );
    });
  }

  Future<void> recordSalePayment({
    required int orderId,
    required int amountMinor,
    required PaymentMethod method,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'Must be > 0');
    }
    return transaction(() async {
      final order = await (select(salesOrders)
            ..where((o) => o.id.equals(orderId)))
          .getSingle();
      if (order.status == SalesStatus.cancelled) {
        throw SaleAlreadyCancelledException(order.number);
      }
      final remaining = order.totalMinor - order.paidMinor;
      if (amountMinor > remaining) {
        throw SaleOverpaymentException(remaining);
      }

      final newPaid = order.paidMinor + amountMinor;
      final newStatus =
          newPaid >= order.totalMinor ? SalesStatus.completed : order.status;

      await (update(salesOrders)..where((o) => o.id.equals(orderId))).write(
        SalesOrdersCompanion(
          paidMinor: Value(newPaid),
          status: Value(newStatus),
        ),
      );
      final payId = await into(payments).insert(PaymentsCompanion.insert(
        orderId: Value(orderId),
        amountMinor: amountMinor,
        method: method,
      ));
      await audit('sale.payment', 'payment', payId,
          detail: '${order.number}:$amountMinor');
    });
  }

  /// Cancels a sale in ONE transaction: returns stock for every item,
  /// writes stock_movements (reason=returned), sets status=cancelled, and audits.
  Future<void> cancelSale(int orderId) {
    return transaction(() async {
      final order = await (select(salesOrders)
            ..where((o) => o.id.equals(orderId)))
          .getSingle();
      if (order.status == SalesStatus.cancelled) {
        throw SaleAlreadyCancelledException(order.number);
      }

      final items = await (select(salesOrderItems)
            ..where((i) => i.orderId.equals(orderId)))
          .get();

      for (final item in items) {
        await customUpdate(
          'UPDATE products SET stock_qty = stock_qty + ? WHERE id = ?',
          variables: [
            Variable.withInt(item.qty),
            Variable.withInt(item.productId),
          ],
          updates: {products},
        );
        await into(stockMovements).insert(StockMovementsCompanion.insert(
          productId: item.productId,
          delta: item.qty,
          reason: StockReason.returned,
          refId: Value(orderId),
          note: Value('Cancelled ${order.number}'),
        ));
      }

      await (update(salesOrders)..where((o) => o.id.equals(orderId))).write(
        const SalesOrdersCompanion(status: Value(SalesStatus.cancelled)),
      );
      await audit('sale.cancel', 'sales_order', orderId, detail: order.number);
    });
  }

  Stream<CustomerStatement?> watchCustomerStatement(int customerId) {
    final custStream = (select(customers)
          ..where((c) => c.id.equals(customerId)))
        .watchSingleOrNull();

    return custStream.asyncMap((customer) async {
      if (customer == null) return null;
      final orderRows = await (select(salesOrders)
            ..where((o) => o.customerId.equals(customerId))
            ..orderBy([(o) => OrderingTerm.desc(o.createdAt)]))
          .get();

      final orderIds = [for (final o in orderRows) o.id];
      final payRows = orderIds.isEmpty
          ? <Payment>[]
          : await (select(payments)
                ..where((p) => p.orderId.isIn(orderIds))
                ..orderBy([(p) => OrderingTerm.desc(p.receivedAt)]))
              .get();

      var owed = 0;
      for (final o in orderRows) {
        if (o.status != SalesStatus.cancelled) {
          owed += (o.totalMinor - o.paidMinor).clamp(0, o.totalMinor);
        }
      }

      return CustomerStatement(
        customer: customer,
        orders: orderRows,
        payments: payRows,
        totalOwedMinor: owed,
      );
    });
  }
}

QueryExecutor _openEncrypted(String hexKey, String fileName) {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, fileName));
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
