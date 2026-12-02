import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import '../reports/pdf_service.dart';

final _saleDetailProvider = StreamProvider.family<SaleDetail?, int>(
  (ref, id) => ref.watch(databaseProvider).watchSaleDetail(id),
);

class SaleDetailScreen extends ConsumerStatefulWidget {
  const SaleDetailScreen({super.key, required this.orderId});
  final int orderId;

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen> {
  bool _sharing = false;
  bool _cancelling = false;

  Future<void> _sharePdf(SaleDetail detail) async {
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to export ${detail.order.number} PDF',
    );
    if (!authed || !mounted) return;
    setState(() => _sharing = true);
    try {
      final db = ref.read(databaseProvider);
      final biz = await db.getBusinessSettings();
      final bytes = await PdfService.buildInvoicePdf(detail, biz);
      await PdfService.sharePdf(bytes, '${detail.order.number}.pdf');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not create the PDF. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _confirmCancel(SaleDetail detail) async {
    final o = detail.order;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel ${o.number}?'),
        content: Text(
          'Cancelling ${o.number} will return all item quantities back to inventory.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep invoice'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.negative,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel sale'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to cancel ${o.number}',
    );
    if (!authed || !mounted) return;

    setState(() => _cancelling = true);
    try {
      await ref.read(databaseProvider).cancelSale(o.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${o.number} cancelled and stock returned.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not cancel the invoice. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  void _openPaymentSheet(SaleDetail detail) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecordPaymentSheet(detail: detail),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_saleDetailProvider(widget.orderId));

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Invoice'),
            Expanded(
              child: async.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load invoice',
                  message: 'Please close and reopen the app.',
                ),
                data: (detail) {
                  if (detail == null) {
                    return const EmptyState(
                      title: 'Invoice not found',
                      message: 'It may have been removed.',
                    );
                  }
                  final o = detail.order;
                  final due = detail.dueMinor;
                  final isCancelled = o.status == SalesStatus.cancelled;
                  final (label, color) = switch (o) {
                    _ when isCancelled => ('Cancelled', AppColors.muted),
                    _ when o.paidMinor >= o.totalMinor =>
                      ('Paid', AppColors.positive),
                    _ when o.paidMinor > 0 =>
                      ('Part paid', AppColors.warning),
                    _ => ('Unpaid', AppColors.negative),
                  };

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
                                Expanded(
                                  child: Text(
                                    o.number,
                                    style: AppTypography.heading(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                StatusChip(label: label, color: color),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              detail.customerName,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 14),
                            ),
                            Text(
                              DateFormat('MMM d, yyyy  •  h:mm a')
                                  .format(o.createdAt),
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 12),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                _HeroCol(
                                    label: 'Total',
                                    value: Money.format(o.totalMinor)),
                                const SizedBox(width: 14),
                                _HeroCol(
                                    label: 'Paid',
                                    value: Money.format(o.paidMinor)),
                                const SizedBox(width: 14),
                                _HeroCol(
                                  label: 'Balance due',
                                  value: Money.format(due),
                                  accent: due > 0 && !isCancelled
                                      ? AppColors.lime
                                      : AppColors.positive,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (due > 0 && !isCancelled) ...[
                            Expanded(
                              child: FilledButton(
                                onPressed: () => _openPaymentSheet(detail),
                                child: const Text('Record payment'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  _sharing ? null : () => _sharePdf(detail),
                              icon: const Icon(Icons.picture_as_pdf_rounded,
                                  size: 18),
                              label: const Text('Share PDF'),
                            ),
                          ),
                        ],
                      ),
                      if (!isCancelled) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.negative,
                            side: const BorderSide(color: AppColors.line),
                          ),
                          onPressed: _cancelling
                              ? null
                              : () => _confirmCancel(detail),
                          child: const Text('Cancel sale'),
                        ),
                      ],
                      const SectionHeader(title: 'Items'),
                      for (final line in detail.items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TileCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(line.product.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      Text(
                                        '${line.item.qty} × ${Money.format(line.item.unitPriceMinor)}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Money.format(line.item.qty *
                                      line.item.unitPriceMinor),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (detail.payments.isNotEmpty) ...[
                        const SectionHeader(title: 'Payments'),
                        for (final p in detail.payments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TileCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(_methodLabel(p.method),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text(
                                          DateFormat('MMM d, yyyy  •  h:mm a')
                                              .format(p.receivedAt),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted),
                                        ),
                                      ],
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

class _HeroCol extends StatelessWidget {
  const _HeroCol({required this.label, required this.value, this.accent});
  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: accent ?? Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordPaymentSheet extends ConsumerStatefulWidget {
  const _RecordPaymentSheet({required this.detail});
  final SaleDetail detail;

  @override
  ConsumerState<_RecordPaymentSheet> createState() =>
      _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends ConsumerState<_RecordPaymentSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  PaymentMethod _method = PaymentMethod.cash;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: (widget.detail.dueMinor / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final minor = Money.parseMinor(_amount.text)!;
    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).recordSalePayment(
            orderId: widget.detail.order.id,
            amountMinor: minor,
            method: _method,
          );
      if (mounted) Navigator.of(context).pop();
    } on SaleOverpaymentException {
      setState(() {
        _saving = false;
        _error = 'Cannot exceed ${Money.format(widget.detail.dueMinor)}';
      });
    } catch (_) {
      setState(() {
        _saving = false;
        _error = 'Could not record payment. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;
    final due = widget.detail.dueMinor;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Record payment',
                style: AppTypography.heading(
                    fontSize: 20, fontWeight: FontWeight.w700),
              ),
              Text(
                '${widget.detail.order.number}  •  Due ${Money.format(due)}',
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  errorText: _error,
                ),
                validator: (v) {
                  final m = Money.parseMinor(v ?? '');
                  if (m == null || m <= 0) return 'Enter an amount above 0';
                  if (m > due) return 'Cannot exceed ${Money.format(due)}';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PaymentMethod>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Method'),
                items: const [
                  DropdownMenuItem(
                      value: PaymentMethod.cash, child: Text('Cash')),
                  DropdownMenuItem(
                      value: PaymentMethod.card, child: Text('Card')),
                  DropdownMenuItem(
                      value: PaymentMethod.bankTransfer,
                      child: Text('Bank transfer')),
                  DropdownMenuItem(
                      value: PaymentMethod.cheque, child: Text('Cheque')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _method = v);
                },
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: const Text('Save payment'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _methodLabel(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => 'Cash',
      PaymentMethod.card => 'Card',
      PaymentMethod.bankTransfer => 'Bank transfer',
      PaymentMethod.cheque => 'Cheque',
      PaymentMethod.other => 'Other',
    };
