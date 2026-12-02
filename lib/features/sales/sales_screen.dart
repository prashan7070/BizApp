import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/pill_tabs.dart';

final _allSalesProvider = StreamProvider<List<SaleRow>>(
    (ref) => ref.watch(databaseProvider).watchSales());

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});
  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  int _tab = 0; // 0 all, 1 unpaid

  @override
  Widget build(BuildContext context) {
    final sales = ref.watch(_allSalesProvider);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Sales',
              trailing: CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: 'New sale',
                onPressed: () => context.push('/sales/new'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: PillTabs(
                labels: const ['All', 'Unpaid'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            Expanded(
              child: sales.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                    title: 'Couldn\'t load sales',
                    message: 'Please close and reopen the app.'),
                data: (all) {
                  final list = _tab == 0
                      ? all
                      : all
                          .where((r) =>
                              r.order.status != SalesStatus.cancelled &&
                              r.order.paidMinor < r.order.totalMinor)
                          .toList();
                  if (list.isEmpty) {
                    return EmptyState(
                      title: _tab == 0 ? 'No sales yet' : 'Nothing unpaid',
                      message: _tab == 0
                          ? 'Create your first sale to see it here.'
                          : 'Every invoice has been paid in full.',
                      actionLabel: _tab == 0 ? 'New sale' : null,
                      onAction: () => context.push('/sales/new'),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _SaleTile(row: list[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaleTile extends StatelessWidget {
  const _SaleTile({required this.row});
  final SaleRow row;

  @override
  Widget build(BuildContext context) {
    final o = row.order;
    final (label, color) = switch (o) {
      _ when o.status == SalesStatus.cancelled => ('Cancelled', AppColors.muted),
      _ when o.paidMinor >= o.totalMinor => ('Paid', AppColors.positive),
      _ when o.paidMinor > 0 => ('Part paid', AppColors.warning),
      _ => ('Unpaid', AppColors.negative),
    };
    return TileCard(
      onTap: () => context.push('/sales/${o.id}'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.customerName,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                    '${o.number}  •  ${DateFormat('MMM d, h:mm a').format(o.createdAt)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Money.format(o.totalMinor),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              StatusChip(label: label, color: color),
            ],
          ),
        ],
      ),
    );
  }
}
