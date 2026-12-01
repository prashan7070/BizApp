import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/database/tables.dart';
import 'package:bizapp/core/utils/money.dart';
import 'package:bizapp/core/widgets/app_background.dart';
import 'package:bizapp/core/widgets/stat_tile.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Money parses and rejects bad input', () {
    expect(Money.parseMinor('1,250.50'), 125050);
    expect(Money.parseMinor('abc'), isNull);
    expect(Money.parseMinor('-5'), isNull);
  });

  group('AppDatabase', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('sale deducts stock and records payment', () async {
      final id = await db.addProduct(
          sku: 'A', name: 'Item', costMinor: 100, priceMinor: 200, openingStock: 5);
      final product = await (db.select(db.products)..where((p) => p.id.equals(id))).getSingle();
      await db.createSale(lines: [SaleLine(product, 2)], paidMinor: 400);
      final after = await (db.select(db.products)..where((p) => p.id.equals(id))).getSingle();
      expect(after.stockQty, 3);
      final orders = await db.select(db.salesOrders).get();
      expect(orders.single.totalMinor, 400);
      expect(orders.single.status, SalesStatus.confirmed);
    });

    test('cannot oversell and nothing is saved on failure', () async {
      final id = await db.addProduct(
          sku: 'B', name: 'Item', costMinor: 100, priceMinor: 200, openingStock: 1);
      final product = await (db.select(db.products)..where((p) => p.id.equals(id))).getSingle();
      expect(() => db.createSale(lines: [SaleLine(product, 2)], paidMinor: 0),
          throwsA(isA<InsufficientStockException>()));
      await Future<void>.delayed(Duration.zero);
      expect(await db.select(db.salesOrders).get(), isEmpty);
    });
  });

  testWidgets('AppScaffold renders AppBackground behind content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AppScaffold(
          body: Center(child: Text('Hello')),
        ),
      ),
    );
    expect(find.byType(AppBackground), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('StatTile keeps KPI value at 20/600 with delta chip',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StatTile(
            value: 'Rs385K',
            label: 'Revenue',
            deltaPct: 291,
          ),
        ),
      ),
    );
    final valueText = tester.widget<Text>(find.text('Rs385K'));
    expect(valueText.style?.fontSize, 20);
    expect(valueText.style?.fontWeight, FontWeight.w600);
    expect(find.text('+291%'), findsOneWidget);
  });
}
