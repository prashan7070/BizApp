import 'dart:math';

import 'package:drift/drift.dart';

import '../../features/team/team_logic.dart';
import 'app_database.dart';
import 'tables.dart';

/// Fills an empty database with realistic sample data so every screen has
/// something to show during development. It only runs in debug builds
/// (see main.dart) and never touches a database that already has products.
class DemoSeeder {
  DemoSeeder(this.db);
  final AppDatabase db;

  Future<void> seedIfEmpty() async {
    final existing = await (db.select(db.products)..limit(1)).get();
    if (existing.isNotEmpty) return;

    final rnd = Random(42);

    final customerNames = [
      ('Nimal Perera', '+94 77 123 4567'),
      ('Kavindi Silva', '+94 71 234 5678'),
      ('Ceylon Traders', '+94 11 234 1100'),
      ('Lanka Mart', '+94 11 555 0199'),
      ('Sunil Fernando', '+94 76 345 6789'),
      ('Ishara Hotels', '+94 81 222 3344'),
    ];
    final customerIds = <int>[];
    for (final c in customerNames) {
      customerIds.add(await db.into(db.customers).insert(
          CustomersCompanion.insert(name: c.$1, phone: Value(c.$2))));
    }

    // (sku, name, category, cost, price, stock, reorder) money in minor units
    final productRows = [
      ('RC-5', 'Samba Rice 5kg', 'Grocery', 95000, 125000, 48, 10),
      ('SG-1', 'Sugar 1kg', 'Grocery', 21000, 26000, 6, 15),
      ('TE-400', 'Ceylon Tea 400g', 'Beverages', 52000, 69000, 32, 8),
      ('CO-1L', 'Coconut Oil 1L', 'Grocery', 82000, 98000, 4, 10),
      ('SP-100', 'Curry Powder 100g', 'Spices', 9000, 14000, 60, 12),
      ('MK-1', 'Milk Powder 400g', 'Dairy', 78000, 95000, 22, 10),
      ('SO-1', 'Soap Bar', 'Household', 6500, 9500, 90, 20),
      ('DT-1L', 'Detergent 1L', 'Household', 29000, 38000, 3, 8),
    ];
    final productIds = <int>[];
    for (final r in productRows) {
      productIds.add(await db.addProduct(
        sku: r.$1,
        name: r.$2,
        category: r.$3,
        costMinor: r.$4,
        priceMinor: r.$5,
        openingStock: r.$6,
        reorderLevel: r.$7,
      ));
    }
    final allProducts = await db.select(db.products).get();
    final priceOf = {for (final p in allProducts) p.id: p};

    final now = DateTime.now();
    var n = 0;
    for (var daysAgo = 0; daysAgo < 400; daysAgo += 1) {
      final ordersToday = daysAgo < 14 ? 1 + rnd.nextInt(3) : (rnd.nextInt(4) == 0 ? 1 : 0);
      for (var k = 0; k < ordersToday; k++) {
        n++;
        final when = DateTime(now.year, now.month, now.day - daysAgo,
            8 + rnd.nextInt(10), rnd.nextInt(60));
        if (when.isAfter(now)) continue;

        final lineCount = 1 + rnd.nextInt(3);
        var total = 0;
        final lines = <(int, int)>[];
        for (var i = 0; i < lineCount; i++) {
          final pid = productIds[rnd.nextInt(productIds.length)];
          final qty = 1 + rnd.nextInt(5);
          total += priceOf[pid]!.priceMinor * qty;
          lines.add((pid, qty));
        }

        late SalesStatus status;
        late int paid;
        if (daysAgo > 10) {
          status = SalesStatus.completed;
          paid = total;
        } else {
          final roll = rnd.nextInt(4);
          status = const [
            SalesStatus.confirmed,
            SalesStatus.delivered,
            SalesStatus.completed,
            SalesStatus.completed,
          ][roll];
          paid = status == SalesStatus.completed
              ? total
              : (rnd.nextBool() ? total ~/ 2 : 0);
        }

        final id = await db.into(db.salesOrders).insert(
              SalesOrdersCompanion.insert(
                number: 'SO-${n.toString().padLeft(5, '0')}',
                customerId: Value(rnd.nextInt(5) == 0
                    ? null
                    : customerIds[rnd.nextInt(customerIds.length)]),
                status: status,
                totalMinor: total,
                paidMinor: Value(paid),
                dueDate: Value(when.add(const Duration(days: 7))),
                createdAt: Value(when),
              ),
            );
        for (final l in lines) {
          final prod = priceOf[l.$1]!;
          await db.into(db.salesOrderItems).insert(
                SalesOrderItemsCompanion.insert(
                  orderId: id,
                  productId: l.$1,
                  qty: l.$2,
                  unitPriceMinor: prod.priceMinor,
                  unitCostMinor: prod.costMinor,
                ),
              );
        }
      }
    }

    // Seed suppliers and sample purchase orders for Stage B screens.
    final supplierData = [
      ('Lanka Agro Wholesale', '+94 11 267 8890', 'orders@lankaagro.lk'),
      ('Colombo Packaging', '+94 11 450 2211', 'sales@colombopack.lk'),
      ('Ceylon Spice Mills', '+94 81 244 7788', 'hello@ceylonspices.lk'),
      ('Metro Distributors', '+94 77 900 1122', null),
    ];
    final supplierIds = <int>[];
    for (final s in supplierData) {
      supplierIds.add(await db.into(db.suppliers).insert(
            SuppliersCompanion.insert(
              name: s.$1,
              phone: Value(s.$2),
              email: Value(s.$3),
            ),
          ));
    }

    // PO-00001: Ordered (waiting for delivery)
    final po1Total = allProducts[1].costMinor * 20 + allProducts[3].costMinor * 15;
    final po1Id = await db.into(db.purchaseOrders).insert(
          PurchaseOrdersCompanion.insert(
            number: 'PO-00001',
            supplierId: supplierIds[0],
            status: PurchaseStatus.ordered,
            totalMinor: po1Total,
            expectedDate: Value(now.add(const Duration(days: 3))),
            createdAt: Value(now.subtract(const Duration(days: 1))),
          ),
        );
    await db.into(db.purchaseOrderItems).insert(PurchaseOrderItemsCompanion.insert(
          orderId: po1Id,
          productId: allProducts[1].id,
          qty: 20,
          unitCostMinor: allProducts[1].costMinor,
        ));
    await db.into(db.purchaseOrderItems).insert(PurchaseOrderItemsCompanion.insert(
          orderId: po1Id,
          productId: allProducts[3].id,
          qty: 15,
          unitCostMinor: allProducts[3].costMinor,
        ));

    // PO-00002: Received & partially paid
    final po2Total = allProducts[0].costMinor * 10;
    final po2Paid = po2Total ~/ 2;
    final po2Id = await db.into(db.purchaseOrders).insert(
          PurchaseOrdersCompanion.insert(
            number: 'PO-00002',
            supplierId: supplierIds[1],
            status: PurchaseStatus.received,
            totalMinor: po2Total,
            paidMinor: Value(po2Paid),
            createdAt: Value(now.subtract(const Duration(days: 5))),
          ),
        );
    await db.into(db.purchaseOrderItems).insert(PurchaseOrderItemsCompanion.insert(
          orderId: po2Id,
          productId: allProducts[0].id,
          qty: 10,
          unitCostMinor: allProducts[0].costMinor,
        ));
    await db.into(db.supplierPayments).insert(SupplierPaymentsCompanion.insert(
          supplierId: supplierIds[1],
          purchaseOrderId: Value(po2Id),
          amountMinor: po2Paid,
          method: PaymentMethod.bankTransfer,
          paidAt: Value(now.subtract(const Duration(days: 4))),
          note: const Value('Advance payment'),
        ));

    // PO-00003: Received & paid in full
    final po3Total = allProducts[4].costMinor * 25;
    final po3Id = await db.into(db.purchaseOrders).insert(
          PurchaseOrdersCompanion.insert(
            number: 'PO-00003',
            supplierId: supplierIds[2],
            status: PurchaseStatus.received,
            totalMinor: po3Total,
            paidMinor: Value(po3Total),
            createdAt: Value(now.subtract(const Duration(days: 12))),
          ),
        );
    await db.into(db.purchaseOrderItems).insert(PurchaseOrderItemsCompanion.insert(
          orderId: po3Id,
          productId: allProducts[4].id,
          qty: 25,
          unitCostMinor: allProducts[4].costMinor,
        ));
    await db.into(db.supplierPayments).insert(SupplierPaymentsCompanion.insert(
          supplierId: supplierIds[2],
          purchaseOrderId: Value(po3Id),
          amountMinor: po3Total,
          method: PaymentMethod.cash,
          paidAt: Value(now.subtract(const Duration(days: 12))),
        ));

    // Seed sample expenses across recent days for Expenses & P&L screens.
    final expenseRows = [
      ('Rent', 4500000, 'Colombo Properties', 'Monthly shop rent', 0),
      ('Utilities', 680000, 'CEB', 'Electricity bill', 1),
      ('Transport', 320000, 'City Courier', 'Delivery van fuel', 2),
      ('Marketing', 250000, 'Social Ads', 'Promo campaign', 4),
      ('Maintenance', 190000, 'CoolTech', 'Fridge servicing', 6),
      ('Salaries', 8500000, 'Staff Payroll', 'Monthly wages', 15),
    ];
    for (final e in expenseRows) {
      await db.into(db.expenses).insert(
            ExpensesCompanion.insert(
              category: e.$1,
              amountMinor: e.$2,
              paidTo: Value(e.$3),
              note: Value(e.$4),
              spentAt: Value(now.subtract(Duration(days: e.$5))),
            ),
          );
    }

    // Seed employees and recent attendance for Team, Attendance & Payroll.
    final staffRows = [
      ('Amali Perera', 'Store Manager', '+94 77 411 2233', 7500000),
      ('Kasun Silva', 'Sales Executive', '+94 71 522 3344', 5200000),
      ('Nadeesha Jayawardena', 'Inventory Clerk', '+94 76 633 4455', 4800000),
      ('Ruwan Fernando', 'Delivery Driver', '+94 77 744 5566', 4500000),
    ];
    final empIds = <int>[];
    for (final s in staffRows) {
      empIds.add(await db.into(db.employees).insert(
            EmployeesCompanion.insert(
              name: s.$1,
              jobTitle: Value(s.$2),
              phone: Value(s.$3),
              monthlySalaryMinor: Value(s.$4),
            ),
          ));
    }

    for (var dayOffset = 1; dayOffset <= 7; dayOffset++) {
      final d = now.subtract(Duration(days: dayOffset));
      if (d.month != now.month) continue;
      final dk = formatDateKey(d);
      for (var i = 0; i < empIds.length; i++) {
        AttendanceStatus status = AttendanceStatus.present;
        if (i == 1 && dayOffset == 3) status = AttendanceStatus.halfDay;
        if (i == 2 && dayOffset == 2) status = AttendanceStatus.absent;
        if (i == 3 && (dayOffset == 2 || dayOffset == 5)) {
          status = AttendanceStatus.absent;
        }
        await db.into(db.attendance).insert(
              AttendanceCompanion.insert(
                employeeId: empIds[i],
                date: dk,
                status: status,
              ),
            );
      }
    }
  }
}
