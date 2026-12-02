import 'package:drift/drift.dart';

// ---------------------------------------------------------------------------
// Enums (stored as text, e.g. "confirmed")
// ---------------------------------------------------------------------------
enum SalesStatus { draft, confirmed, delivered, completed, cancelled }

enum PurchaseStatus { draft, ordered, received, cancelled }

enum StockReason { opening, sale, purchase, adjustment, returned }

enum PaymentMethod { cash, card, bankTransfer, cheque, other }

enum UserRole { owner, manager, cashier, accountant }

enum AttendanceStatus { present, absent, leave, halfDay }

// ---------------------------------------------------------------------------
// People
// ---------------------------------------------------------------------------
class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get role => textEnum<UserRole>()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get address => text().nullable()();
  IntColumn get creditLimitMinor => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Suppliers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get address => text().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Employees extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get jobTitle => text().nullable()();
  TextColumn get phone => text().nullable()();
  IntColumn get monthlySalaryMinor => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get joinedAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Inventory
// ---------------------------------------------------------------------------
class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get sku => text().withLength(min: 1, max: 64).unique()();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  TextColumn get category => text().nullable()();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  IntColumn get costMinor => integer()();
  IntColumn get priceMinor => integer()();
  IntColumn get stockQty => integer().withDefault(const Constant(0))();
  IntColumn get reorderLevel => integer().withDefault(const Constant(5))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Append-only ledger of every stock change. Never edited, only added to.
@TableIndex(name: 'idx_stock_product', columns: {#productId})
class StockMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get delta => integer()(); // + in, - out
  TextColumn get reason => textEnum<StockReason>()();
  IntColumn get refId => integer().nullable()(); // order id etc.
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Sales
// ---------------------------------------------------------------------------
@TableIndex(name: 'idx_sales_created', columns: {#createdAt})
@TableIndex(name: 'idx_sales_customer', columns: {#customerId})
class SalesOrders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get number => text().unique()(); // SO-00001
  IntColumn get customerId =>
      integer().nullable().references(Customers, #id)(); // null = walk-in
  TextColumn get status => textEnum<SalesStatus>()();
  IntColumn get totalMinor => integer()();
  IntColumn get paidMinor => integer().withDefault(const Constant(0))();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get createdBy => integer().nullable().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class SalesOrderItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().references(SalesOrders, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get qty => integer()();
  IntColumn get unitPriceMinor => integer()();
  // Cost is copied at sale time so profit reports stay correct later.
  IntColumn get unitCostMinor => integer()();
}

class Payments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().nullable().references(SalesOrders, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get method => textEnum<PaymentMethod>()();
  DateTimeColumn get receivedAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Purchasing & accounting
// ---------------------------------------------------------------------------
@TableIndex(name: 'idx_purchase_supplier', columns: {#supplierId})
class PurchaseOrders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get number => text().unique()(); // PO-00001
  IntColumn get supplierId => integer().references(Suppliers, #id)();
  TextColumn get status => textEnum<PurchaseStatus>()();
  IntColumn get totalMinor => integer()();
  IntColumn get paidMinor => integer().withDefault(const Constant(0))();
  DateTimeColumn get expectedDate => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class PurchaseOrderItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().references(PurchaseOrders, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get qty => integer()();
  IntColumn get unitCostMinor => integer()();
}

class SupplierPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get supplierId => integer().references(Suppliers, #id)();
  IntColumn get purchaseOrderId =>
      integer().nullable().references(PurchaseOrders, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get method => textEnum<PaymentMethod>()();
  DateTimeColumn get paidAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get note => text().nullable()();
}

class ExpenseCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80).unique()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get category => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get paidTo => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get spentAt => dateTime().withDefault(currentDateAndTime)();
}

// ---------------------------------------------------------------------------
// Team (attendance & payroll)
// ---------------------------------------------------------------------------
class Attendance extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get employeeId => integer().references(Employees, #id)();
  TextColumn get date => text()(); // YYYY-MM-DD
  TextColumn get status => textEnum<AttendanceStatus>()();
  TextColumn get note => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {employeeId, date},
      ];
}

class PayrollRuns extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get month => text()(); // YYYY-MM
  IntColumn get employeeId => integer().references(Employees, #id)();
  IntColumn get baseMinor => integer()();
  IntColumn get deductionsMinor => integer().withDefault(const Constant(0))();
  IntColumn get bonusMinor => integer().withDefault(const Constant(0))();
  IntColumn get netMinor => integer()();
  DateTimeColumn get paidAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {month, employeeId},
      ];
}

// ---------------------------------------------------------------------------
// Business profile
// ---------------------------------------------------------------------------
class BusinessSettings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get businessName =>
      text().withDefault(const Constant('My Business'))();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get taxId => text().nullable()();
  TextColumn get currencySymbol =>
      text().withDefault(const Constant('Rs'))();
}

// ---------------------------------------------------------------------------
// Security trail
// ---------------------------------------------------------------------------
@TableIndex(name: 'idx_audit_at', columns: {#at})
class AuditLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get at => dateTime().withDefault(currentDateAndTime)();
  IntColumn get userId => integer().nullable()();
  TextColumn get action => text()(); // e.g. sale.create
  TextColumn get entity => text()(); // e.g. sales_order
  IntColumn get entityId => integer().nullable()();
  TextColumn get detail => text().nullable()();
}
