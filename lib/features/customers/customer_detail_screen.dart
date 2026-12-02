import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';

final _customerStatementProvider =
    StreamProvider.family<CustomerStatement?, int>(
  (ref, id) => ref.watch(databaseProvider).watchCustomerStatement(id),
);

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final int customerId;

  Future<void> _launch(BuildContext context, Uri uri, String failMsg) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failMsg)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_customerStatementProvider(customerId));

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Customer'),
            Expanded(
              child: async.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load customer',
                  message: 'Please close and reopen the app.',
                ),
                data: (st) {
                  if (st == null) {
                    return const EmptyState(
                      title: 'Customer not found',
                      message: 'They may have been removed.',
                    );
                  }
                  final c = st.customer;
                  final digits =
                      (c.phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
                  final waDigits = digits.replaceAll('+', '');

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      DarkCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Avatar(name: c.name, size: 48),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        style: AppTypography.heading(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (c.phone != null)
                                        Text(c.phone!,
                                            style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 13)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            const Text('Total owed',
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(
                              Money.format(st.totalOwedMinor),
                              style: AppTypography.number(
                                color: st.totalOwedMinor > 0
                                    ? AppColors.lime
                                    : AppColors.positive,
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: digits.isEmpty
                                  ? null
                                  : () => _launch(
                                        context,
                                        Uri.parse('tel:$digits'),
                                        'Could not open the phone dialer.',
                                      ),
                              icon: const Icon(Icons.call_rounded, size: 18),
                              label: const Text('Call'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: waDigits.isEmpty
                                  ? null
                                  : () => _launch(
                                        context,
                                        Uri.parse('https://wa.me/$waDigits'),
                                        'Could not open WhatsApp.',
                                      ),
                              icon: const Icon(Icons.chat_rounded, size: 18),
                              label: const Text('WhatsApp'),
                            ),
                          ),
                        ],
                      ),
                      const SectionHeader(title: 'Invoices'),
                      if (st.orders.isEmpty)
                        const EmptyState(
                          title: 'No invoices yet',
                          message: 'Sales to this customer will appear here.',
                        )
                      else
                        for (final o in st.orders)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TileCard(
                              onTap: () => context.push('/sales/${o.id}'),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(o.number,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text(
                                          DateFormat('MMM d, yyyy')
                                              .format(o.createdAt),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(Money.format(o.totalMinor),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      if (o.status == SalesStatus.cancelled)
                                        const Text('Cancelled',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: AppColors.muted))
                                      else if (o.paidMinor < o.totalMinor)
                                        Text(
                                          'Due ${Money.format(o.totalMinor - o.paidMinor, compact: true)}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.negative,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        )
                                      else
                                        const Text('Paid',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.positive,
                                              fontWeight: FontWeight.w600,
                                            )),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      if (st.payments.isNotEmpty) ...[
                        const SectionHeader(title: 'Payments'),
                        for (final p in st.payments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TileCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      DateFormat('MMM d, yyyy')
                                          .format(p.receivedAt),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                  Text(
                                    Money.format(p.amountMinor),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.positive,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ],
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
