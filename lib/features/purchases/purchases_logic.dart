import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';

class PurchaseAlreadyReceivedException implements Exception {
  PurchaseAlreadyReceivedException(this.orderNumber);
  final String orderNumber;
  @override
  String toString() => 'Purchase order $orderNumber has already been received.';
}

class OverpaymentException implements Exception {
  OverpaymentException(this.remainingMinor);
  final int remainingMinor;
  @override
  String toString() => 'Payment exceeds the remaining balance due.';
}

class PurchaseLine {
  const PurchaseLine({
    required this.product,
    required this.qty,
    required this.unitCostMinor,
  });

  final Product product;
  final int qty;
  final int unitCostMinor;

  int get lineTotalMinor => unitCostMinor * qty;
}

class SupplierBalance {
  const SupplierBalance({
    required this.supplier,
    required this.dueMinor,
    required this.orderCount,
  });

  final Supplier supplier;
  final int dueMinor;
  final int orderCount;
}

class PurchaseOrderRow {
  const PurchaseOrderRow(this.order, this.supplier);
  final PurchaseOrder order;
  final Supplier supplier;
}

class PurchaseOrderItemDetail {
  const PurchaseOrderItemDetail(this.item, this.product);
  final PurchaseOrderItem item;
  final Product product;
}

class PurchaseOrderDetail {
  const PurchaseOrderDetail({
    required this.order,
    required this.supplier,
    required this.items,
    required this.payments,
  });

  final PurchaseOrder order;
  final Supplier supplier;
  final List<PurchaseOrderItemDetail> items;
  final List<SupplierPayment> payments;

  int get dueMinor =>
      (order.totalMinor - order.paidMinor).clamp(0, order.totalMinor);
}

/// Pure helpers for purchase order totals and payment validation.
int calculatePurchaseTotalMinor(Iterable<PurchaseLine> lines) =>
    lines.fold<int>(0, (sum, l) => sum + l.lineTotalMinor);

int remainingPurchaseDueMinor({
  required int totalMinor,
  required int paidMinor,
}) =>
    (totalMinor - paidMinor).clamp(0, totalMinor);

bool canReceivePurchaseStatus(PurchaseStatus status) =>
    status == PurchaseStatus.draft || status == PurchaseStatus.ordered;
