import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/pill_tabs.dart';
import 'purchases_logic.dart';

final _allPurchasesProvider = StreamProvider<List<PurchaseOrderRow>>(
  (ref) => ref.watch(databaseProvider).watchPurchaseOrders(),
);

class PurchaseOrdersScreen extends ConsumerStatefulWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  ConsumerState<PurchaseOrdersScreen> createState() =>
      _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends ConsumerState<PurchaseOrdersScreen> {
  int _tab = 0; // 0 All, 1 Ordered, 2 Received, 3 Unpaid

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(_allPurchasesProvider);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Purchases',
              trailing: CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: 'New purchase order',
                onPressed: () => context.push('/purchases/new'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: TileCard(
                onTap: () => context.push('/suppliers'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: const Row(
                  children: [
                    Icon(Icons.storefront_rounded, size: 20),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Suppliers & balances',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: PillTabs(
                labels: const ['All', 'Ordered', 'Received', 'Unpaid'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            Expanded(
              child: orders.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load purchase orders',
                  message: 'Please close and reopen the app.',
                ),
                data: (all) {
                  final list = switch (_tab) {
                    1 => all
                        .where((r) => r.order.status == PurchaseStatus.ordered)
                        .toList(),
                    2 => all
                        .where((r) => r.order.status == PurchaseStatus.received)
                        .toList(),
                    3 => all
                        .where((r) =>
                            r.order.status != PurchaseStatus.cancelled &&
                            r.order.paidMinor < r.order.totalMinor)
                        .toList(),
                    _ => all,
                  };

                  if (list.isEmpty) {
                    return EmptyState(
                      title: _tab == 0
                          ? 'No purchase orders yet'
                          : 'Nothing in this filter',
                      message: _tab == 0
                          ? 'Create a purchase order to restock from a supplier.'
                          : 'Switch tabs or create a new purchase order.',
                      actionLabel: _tab == 0 ? 'New purchase order' : null,
                      onAction: () => context.push('/purchases/new'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _PurchaseTile(row: list[i]),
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

class _PurchaseTile extends StatelessWidget {
  const _PurchaseTile({required this.row});
  final PurchaseOrderRow row;

  @override
  Widget build(BuildContext context) {
    final o = row.order;
    final (label, color) = switch (o.status) {
      PurchaseStatus.draft => ('Draft', AppColors.muted),
      PurchaseStatus.ordered => ('Ordered', AppColors.warning),
      PurchaseStatus.received => ('Received', AppColors.positive),
      PurchaseStatus.cancelled => ('Cancelled', AppColors.negative),
    };
    final due = remainingPurchaseDueMinor(
      totalMinor: o.totalMinor,
      paidMinor: o.paidMinor,
    );

    return TileCard(
      onTap: () => context.push('/purchases/${o.id}'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.supplier.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  '${o.number}  •  ${DateFormat('MMM d').format(o.createdAt)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Money.format(o.totalMinor),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (due > 0 && o.status != PurchaseStatus.cancelled) ...[
                    Text(
                      'Due ${Money.format(due, compact: true)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.negative,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  StatusChip(label: label, color: color),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
