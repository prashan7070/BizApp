import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';

enum Period { today, week, month, year }

extension PeriodX on Period {
  String get label => switch (this) {
        Period.today => 'Today',
        Period.week => 'Week',
        Period.month => 'Month',
        Period.year => 'Year',
      };

  /// Start of the current window and of the equally long previous window.
  (DateTime start, DateTime prevStart) windows(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (this) {
      case Period.today:
        return (today, today.subtract(const Duration(days: 1)));
      case Period.week:
        final s = today.subtract(Duration(days: today.weekday - 1));
        return (s, s.subtract(const Duration(days: 7)));
      case Period.month:
        final s = DateTime(now.year, now.month);
        return (s, DateTime(now.year, now.month - 1));
      case Period.year:
        final s = DateTime(now.year);
        return (s, DateTime(now.year - 1));
    }
  }
}

class BarPoint {
  const BarPoint(this.label, this.valueMinor);
  final String label;
  final int valueMinor;
}

class Summary {
  const Summary({
    required this.revenueMinor,
    required this.prevRevenueMinor,
    required this.orders,
    required this.outstandingMinor,
    required this.bars,
  });

  final int revenueMinor;
  final int prevRevenueMinor;
  final int orders;
  final int outstandingMinor;
  final List<BarPoint> bars;

  /// Percentage change vs the previous period; null when there is no base.
  double? get revenueDeltaPct => prevRevenueMinor == 0
      ? null
      : (revenueMinor - prevRevenueMinor) * 100 / prevRevenueMinor;

  int get averageOrderMinor => orders == 0 ? 0 : revenueMinor ~/ orders;
}

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

Summary buildSummary(Period period, List<SalesOrder> orders, DateTime now) {
  final (start, prevStart) = period.windows(now);

  var revenue = 0, prev = 0, count = 0, outstanding = 0;
  for (final o in orders) {
    if (!o.createdAt.isBefore(start)) {
      revenue += o.totalMinor;
      count++;
      outstanding += (o.totalMinor - o.paidMinor);
    } else if (!o.createdAt.isBefore(prevStart)) {
      prev += o.totalMinor;
    }
  }

  List<BarPoint> bars;
  switch (period) {
    case Period.today:
      bars = List.generate(6, (i) {
        final from = start.add(Duration(hours: i * 4));
        final to = from.add(const Duration(hours: 4));
        final sum = orders
            .where((o) => !o.createdAt.isBefore(from) && o.createdAt.isBefore(to))
            .fold<int>(0, (s, o) => s + o.totalMinor);
        return BarPoint('${from.hour.toString().padLeft(2, '0')}h', sum);
      });
    case Period.week:
      bars = List.generate(7, (i) {
        final d = start.add(Duration(days: i));
        final sum = orders
            .where((o) =>
                o.createdAt.year == d.year &&
                o.createdAt.month == d.month &&
                o.createdAt.day == d.day)
            .fold<int>(0, (s, o) => s + o.totalMinor);
        return BarPoint(_wd[i], sum);
      });
    case Period.month:
      final days = DateTime(now.year, now.month + 1, 0).day;
      final weeks = (days / 7).ceil();
      bars = List.generate(weeks, (i) {
        final from = start.add(Duration(days: i * 7));
        final to = from.add(const Duration(days: 7));
        final sum = orders
            .where((o) => !o.createdAt.isBefore(from) && o.createdAt.isBefore(to))
            .fold<int>(0, (s, o) => s + o.totalMinor);
        return BarPoint('W${i + 1}', sum);
      });
    case Period.year:
      bars = List.generate(12, (i) {
        final sum = orders
            .where((o) => o.createdAt.year == now.year && o.createdAt.month == i + 1)
            .fold<int>(0, (s, o) => s + o.totalMinor);
        return BarPoint(_mo[i], sum);
      });
  }

  return Summary(
    revenueMinor: revenue,
    prevRevenueMinor: prev,
    orders: count,
    outstandingMinor: outstanding,
    bars: bars,
  );
}

final periodProvider = StateProvider<Period>((ref) => Period.week);

/// Orders from the start of last year onward cover every window we need.
final _ordersProvider = StreamProvider<List<SalesOrder>>((ref) {
  final now = DateTime.now();
  return ref
      .watch(databaseProvider)
      .watchOrdersSince(DateTime(now.year - 1));
});

final summaryProvider = Provider.family<AsyncValue<Summary>, Period>((ref, p) {
  return ref
      .watch(_ordersProvider)
      .whenData((orders) => buildSummary(p, orders, DateTime.now()));
});
