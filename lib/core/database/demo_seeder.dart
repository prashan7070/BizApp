import 'dart:math';

import 'package:drift/drift.dart';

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
  }
}
