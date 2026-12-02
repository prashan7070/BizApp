import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pill_tabs.dart';
import '../../core/widgets/stat_tile.dart';
import '../analytics/analytics_logic.dart';

final _openInvoicesProvider = StreamProvider<List<SaleRow>>(
    (ref) => ref.watch(databaseProvider).watchSales(onlyUnpaid: true, limit: 10));

final _lowStockProvider = StreamProvider<List<Product>>(
    (ref) => ref.watch(databaseProvider).watchLowStock());

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider);
    final summary = ref.watch(summaryProvider(period)).valueOrNull;
    final invoices = ref.watch(_openInvoicesProvider).valueOrNull ?? const [];
    final low = ref.watch(_lowStockProvider).valueOrNull ?? const [];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_greeting(),
                          style: const TextStyle(color: AppColors.muted)),
                      Text('Business overview',
                          style: AppTypography.heading(
                              fontSize: 22, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                CircleIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  onPressed: () => context.push('/settings'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: PillTabs(
              labels: [for (final p in Period.values) p.label],
              index: period.index,
              onChanged: (i) =>
                  ref.read(periodProvider.notifier).state = Period.values[i],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: StatTile(
                    value: Money.format(summary?.revenueMinor ?? 0, compact: true),
                    label: 'Revenue',
                    deltaPct: summary?.revenueDeltaPct,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AnimatedCounter(
                    value: summary?.orders ?? 0,
                    builder: (_, val) => StatTile(
                      value: '$val',
                      label: 'Orders',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    value:
                        Money.format(summary?.outstandingMinor ?? 0, compact: true),
                    label: 'Unpaid',
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SectionHeader(
              title: 'Open invoices',
              actionLabel: 'View all',
              onAction: () => context.push('/sales'),
            ),
          ),
          if (invoices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: EmptyState(
                title: 'All caught up',
                message: 'Invoices that still need payment will appear here.',
              ),
            )
          else
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: invoices.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _InvoiceCard(row: invoices[i]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SectionHeader(
              title: 'Stock alerts',
              actionLabel: 'View stock',
              onAction: () => context.push('/inventory'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: low.isEmpty
                ? const EmptyState(
                    title: 'Stock looks healthy',
                    message: 'Products running low will be listed here.')
                : Column(
                    children: [
                      for (var i = 0; i < low.length; i++)
                        StaggeredEntrance(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TileCard(
                              onTap: () => context.push('/inventory'),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(low[i].name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text(
                                            'Reorder at ${low[i].reorderLevel}',
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted)),
                                      ],
                                    ),
                                  ),
                                  StatusChip(
                                    label: low[i].stockQty == 0
                                        ? 'Out of stock'
                                        : '${low[i].stockQty} left',
                                    color: low[i].stockQty == 0
                                        ? AppColors.negative
                                        : AppColors.warning,
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () => context.push(
                                        '/purchases/new?productId=${low[i].id}'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.ink,
                                      backgroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                      minimumSize: const Size(48, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.padded,
                                      shape: const StadiumBorder(
                                        side: BorderSide(color: AppColors.line),
                                      ),
                                    ),
                                    child: const Text(
                                      'Reorder',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.row});
  final SaleRow row;

  @override
  Widget build(BuildContext context) {
    final o = row.order;
    final progress = o.totalMinor == 0 ? 0.0 : o.paidMinor / o.totalMinor;
    return SizedBox(
      width: 270,
      child: DarkCard(
        onTap: () => context.push('/sales'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(row.customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.heading(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('${o.number}  •  ${Money.format(o.totalMinor)}',
                style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const Spacer(),
            Row(
              children: [
                Expanded(child: LimeProgress(value: progress)),
                const SizedBox(width: 10),
                Text('${(progress * 100).round()}%',
                    style: const TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.schedule, size: 14, color: Colors.white60),
                const SizedBox(width: 6),
                Text(
                  o.dueDate == null
                      ? 'No due date'
                      : DateFormat('MMM d').format(o.dueDate!),
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const Spacer(),
                Text('Due ${Money.format(o.totalMinor - o.paidMinor, compact: true)}',
                    style: const TextStyle(
                        color: AppColors.lime,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
