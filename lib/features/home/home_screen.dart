import 'dart:math' as math;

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
import '../analytics/analytics_logic.dart';

final _openInvoicesProvider = StreamProvider<List<SaleRow>>(
    (ref) => ref.watch(databaseProvider).watchSales(onlyUnpaid: true, limit: 10));

final _lowStockProvider = StreamProvider<List<Product>>(
    (ref) => ref.watch(databaseProvider).watchLowStock());

final _homeBizProvider = StreamProvider<BusinessSetting?>(
    (ref) => ref.watch(databaseProvider).watchBusinessSettings());

const _forestGreen = Color(0xFF1B5E3A);
const _forestDark = Color(0xFF113B24);
const _cardDark = Color(0xFF132019);
const _cardBorder = Color(0xFFE6EBE7);
const _mintSoft = Color(0xFFEBF5EE);
const _amberSoft = Color(0xFFFDF3E1);
const _amberInk = Color(0xFFD98218);
const _redSoft = Color(0xFFFDECEC);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider);
    final summary = ref.watch(summaryProvider(period)).valueOrNull;
    final invoices = ref.watch(_openInvoicesProvider).valueOrNull ?? const [];
    final low = ref.watch(_lowStockProvider).valueOrNull ?? const [];
    final biz = ref.watch(_homeBizProvider).valueOrNull;

    final bizName = biz?.businessName.trim() ?? '';
    final greetingText =
        bizName.isNotEmpty && bizName.toLowerCase() != 'my business'
            ? '${_greeting()}, $bizName'
            : _greeting();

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
                      Text(
                        greetingText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Business overview',
                        style: AppTypography.heading(
                            fontSize: 24, fontWeight: FontWeight.w700),
                      ),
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
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
            child: PillTabs(
              labels: [for (final p in Period.values) p.label],
              index: period.index,
              onChanged: (i) =>
                  ref.read(periodProvider.notifier).state = Period.values[i],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _RevenueHeroCard(
              revenueMinor: summary?.revenueMinor ?? 0,
              deltaPct: summary?.revenueDeltaPct,
              periodLabel: period.label,
              onTap: () => context.go('/analytics'),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedCounter(
                    value: summary?.orders ?? 0,
                    builder: (_, val) => _KpiCard(
                      icon: Icons.receipt_long_outlined,
                      iconBg: _mintSoft,
                      iconColor: _forestGreen,
                      label: 'ORDERS',
                      value: '$val',
                      subtitle: invoices.isEmpty
                          ? 'All settled'
                          : '${invoices.length} open',
                      onTap: () => context.push('/sales'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _KpiCard(
                    icon: Icons.schedule_rounded,
                    iconBg: _amberSoft,
                    iconColor: _amberInk,
                    label: 'UNPAID',
                    value: Money.format(
                      summary?.outstandingMinor ?? 0,
                      compact: true,
                    ),
                    subtitle: invoices.isEmpty
                        ? 'No unpaid bills'
                        : 'Across ${invoices.length} ${invoices.length == 1 ? 'invoice' : 'invoices'}',
                    onTap: () => context.push('/sales'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: _EyebrowSectionHeader(
              eyebrow: 'CASH FLOW',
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
              height: 186,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: invoices.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _InvoiceCard(
                  row: invoices[i],
                  alternate: i.isOdd,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
            child: _EyebrowSectionHeader(
              eyebrow: 'INVENTORY',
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
                            child: _StockAlertCard(
                              product: low[i],
                              onTap: () => context.push('/inventory'),
                              onReorder: () => context.push(
                                  '/purchases/new?productId=${low[i].id}'),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: _SmartRestockBanner(
              lowCount: low.length,
              onTap: () => context.push('/inventory'),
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

class _RevenueHeroCard extends StatefulWidget {
  const _RevenueHeroCard({
    required this.revenueMinor,
    required this.deltaPct,
    required this.periodLabel,
    required this.onTap,
  });

  final int revenueMinor;
  final double? deltaPct;
  final String periodLabel;
  final VoidCallback onTap;

  @override
  State<_RevenueHeroCard> createState() => _RevenueHeroCardState();
}

class _RevenueHeroCardState extends State<_RevenueHeroCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      if (reduce) {
        _ctrl.stop();
        _ctrl.value = 0.5;
      } else {
        _ctrl.repeat(reverse: true);
      }
    } else if (!reduce && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delta = widget.deltaPct;
    final up = (delta ?? 0) >= 0;
    final periodWord = widget.periodLabel == 'Today'
        ? 'day'
        : widget.periodLabel.toLowerCase();

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: widget.onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_forestGreen, _forestDark],
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.ink,
                        size: 20,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'REVENUE',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(widget.revenueMinor),
                        style: AppTypography.number(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (delta != null) ...[
                          Icon(
                            up
                                ? Icons.trending_up_rounded
                                : Icons.trending_down_rounded,
                            size: 16,
                            color:
                                up ? AppColors.lime : const Color(0xFFFF8A8A),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${deltaLabel(delta)} vs last $periodWord',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: up
                                    ? AppColors.lime
                                    : const Color(0xFFFF8A8A),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ] else
                          Flexible(
                            child: Text(
                              'Sales total for ${widget.periodLabel.toLowerCase()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) {
                    final t = _reduceMotion ? 0.5 : _ctrl.value;
                    final bob = _reduceMotion
                        ? 0.0
                        : math.sin(t * math.pi * 2) * 3.0;
                    final pulse =
                        _reduceMotion ? 1.0 : 1.0 + math.sin(t * math.pi) * 0.06;
                    return Transform.translate(
                      offset: Offset(0, bob),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: pulse,
                            child: Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.06),
                                border: Border.all(
                                  color: AppColors.lime.withValues(alpha: 0.22),
                                  width: 1.2,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 62,
                            height: 62,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.09),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _MiniBar(
                                  height: 14 + (_reduceMotion ? 0 : 4 * t),
                                  color: Colors.white54,
                                ),
                                const SizedBox(width: 4),
                                _MiniBar(
                                  height:
                                      20 + (_reduceMotion ? 0 : 5 * (1 - t)),
                                  color: Colors.white70,
                                ),
                                const SizedBox(width: 4),
                                _MiniBar(
                                  height: 28 + (_reduceMotion ? 0 : 4 * t),
                                  color: AppColors.lime,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBar extends StatelessWidget {
  const _MiniBar({required this.height, required this.color});
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: 7,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 19),
              ),
              const SizedBox(height: 14),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: AppTypography.number(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EyebrowSectionHeader extends StatelessWidget {
  const _EyebrowSectionHeader({
    required this.eyebrow,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String eyebrow;
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: const TextStyle(
                  color: _forestGreen,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: AppTypography.heading(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: _forestGreen,
            minimumSize: const Size(48, 36),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_forward_rounded, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.row, required this.alternate});

  final SaleRow row;
  final bool alternate;

  @override
  Widget build(BuildContext context) {
    final o = row.order;
    final progress = o.totalMinor == 0 ? 0.0 : o.paidMinor / o.totalMinor;
    final partPaid = o.paidMinor > 0;

    return SizedBox(
      width: 268,
      child: Material(
        color: alternate ? _forestGreen : _cardDark,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push('/sales/${o.id}'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      o.number,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: partPaid
                            ? AppColors.lime.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        partPaid ? 'Part paid' : 'Unpaid',
                        style: TextStyle(
                          color: partPaid ? AppColors.lime : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  row.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  Money.format(o.totalMinor),
                  style: AppTypography.number(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Text(
                      '${(progress * 100).round()}% paid',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const Spacer(),
                    Text(
                      'Due ${Money.format(o.totalMinor - o.paidMinor, compact: true)}',
                      style: AppTypography.number(
                        color: AppColors.lime,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LimeProgress(value: progress),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.schedule, size: 14, color: Colors.white60),
                    const SizedBox(width: 6),
                    Text(
                      o.dueDate == null
                          ? 'No due date'
                          : 'Due ${DateFormat('MMM dd').format(o.dueDate!)}',
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    const Spacer(),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.08),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StockAlertCard extends StatelessWidget {
  const _StockAlertCard({
    required this.product,
    required this.onTap,
    required this.onReorder,
  });

  final Product product;
  final VoidCallback onTap;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    final critical = product.stockQty <= 3;
    final badgeBg = critical ? _redSoft : _amberSoft;
    final badgeColor = critical ? AppColors.negative : _amberInk;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _cardBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${product.stockQty}',
                      style: AppTypography.number(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Reorder at ${product.reorderLevel} units',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 22, color: Color(0xFFEEF1EF)),
              Row(
                children: [
                  Text(
                    product.stockQty == 0
                        ? 'Out of stock'
                        : '${product.stockQty} left',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: onReorder,
                    style: FilledButton.styleFrom(
                      backgroundColor: _cardDark,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(88, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Reorder'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartRestockBanner extends StatelessWidget {
  const _SmartRestockBanner({
    required this.lowCount,
    required this.onTap,
  });

  final int lowCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = lowCount == 0
        ? 'All inventory items are above reorder levels.'
        : '$lowCount ${lowCount == 1 ? 'item is' : 'items are'} at or below reorder level.';

    return Material(
      color: _mintSoft,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.trending_up_rounded,
                  color: _forestGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Smart restock',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _forestGreen,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
