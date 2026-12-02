import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'purchases_logic.dart';

final _purchaseDetailProvider =
    StreamProvider.family<PurchaseOrderDetail?, int>(
  (ref, id) => ref.watch(databaseProvider).watchPurchaseOrderDetail(id),
);

class PurchaseDetailScreen extends ConsumerStatefulWidget {
  const PurchaseDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  ConsumerState<PurchaseDetailScreen> createState() =>
      _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends ConsumerState<PurchaseDetailScreen> {
  bool _receiving = false;

  Future<void> _markReceived(PurchaseOrderDetail detail) async {
    setState(() => _receiving = true);
    try {
      await ref.read(databaseProvider).receivePurchaseOrder(detail.order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${detail.order.number} received and stock updated.'),
        ),
      );
    } on PurchaseAlreadyReceivedException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not mark order received. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _receiving = false);
    }
  }

  void _openPaySheet(PurchaseOrderDetail detail) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PaySupplierSheet(detail: detail),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_purchaseDetailProvider(widget.orderId));

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Purchase order'),
            Expanded(
              child: async.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load order',
                  message: 'Please close and reopen the app.',
                ),
                data: (detail) {
                  if (detail == null) {
                    return const EmptyState(
                      title: 'Purchase order not found',
                      message: 'It may have been removed.',
                    );
                  }
                  final o = detail.order;
                  final due = detail.dueMinor;
                  final canReceive = canReceivePurchaseStatus(o.status);
                  final canPay =
                      due > 0 && o.status != PurchaseStatus.cancelled;

                  final (statusLabel, statusColor) = switch (o.status) {
                    PurchaseStatus.draft => ('Draft', AppColors.muted),
                    PurchaseStatus.ordered => ('Ordered', AppColors.warning),
                    PurchaseStatus.received => ('Received', AppColors.positive),
                    PurchaseStatus.cancelled =>
                      ('Cancelled', AppColors.negative),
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
                                StatusChip(
                                    label: statusLabel, color: statusColor),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              detail.supplier.name,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 14),
                            ),
                            if (o.expectedDate != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Expected ${DateFormat('MMM d, yyyy').format(o.expectedDate!)}',
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 12),
                              ),
                            ],
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                _SummaryFigure(
                                  label: 'Total',
                                  value: Money.format(o.totalMinor),
                                ),
                                const SizedBox(width: 16),
                                _SummaryFigure(
                                  label: 'Paid',
                                  value: Money.format(o.paidMinor),
                                ),
                                const SizedBox(width: 16),
                                _SummaryFigure(
                                  label: 'Due',
                                  value: Money.format(due),
                                  accent: due > 0
                                      ? AppColors.lime
                                      : AppColors.positive,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (canReceive || canPay) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (canReceive)
                              Expanded(
                                child: FilledButton(
                                  onPressed: _receiving
                                      ? null
                                      : () => _markReceived(detail),
                                  child: const Text('Mark received'),
                                ),
                              ),
                            if (canReceive && canPay) const SizedBox(width: 12),
                            if (canPay)
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _openPaySheet(detail),
                                  child: const Text('Pay supplier'),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SectionHeader(title: 'Items'),
                      for (final item in detail.items)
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
                                      Text(item.product.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      Text(
                                        '${item.item.qty} × ${Money.format(item.item.unitCostMinor)}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Money.format(item.item.qty *
                                      item.item.unitCostMinor),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (detail.payments.isNotEmpty) ...[
                        const SectionHeader(title: 'Payments'),
                        for (final pay in detail.payments)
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
                                        Text(_methodLabel(pay.method),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        Text(
                                          DateFormat('MMM d, yyyy')
                                                  .format(pay.paidAt) +
                                              (pay.note != null
                                                  ? '  •  ${pay.note}'
                                                  : ''),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    Money.format(pay.amountMinor),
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

class _SummaryFigure extends StatelessWidget {
  const _SummaryFigure({
    required this.label,
    required this.value,
    this.accent,
  });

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

class _PaySupplierSheet extends ConsumerStatefulWidget {
  const _PaySupplierSheet({required this.detail});
  final PurchaseOrderDetail detail;

  @override
  ConsumerState<_PaySupplierSheet> createState() => _PaySupplierSheetState();
}

class _PaySupplierSheetState extends ConsumerState<_PaySupplierSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  final _note = TextEditingController();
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
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final minor = Money.parseMinor(_amount.text)!;
    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).paySupplier(
            supplierId: widget.detail.supplier.id,
            purchaseOrderId: widget.detail.order.id,
            amountMinor: minor,
            method: _method,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } on OverpaymentException {
      setState(() {
        _saving = false;
        _error = 'Cannot pay more than ${Money.format(widget.detail.dueMinor)}';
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
              const Text(
                'Pay supplier',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.detail.supplier.name}  •  Due ${Money.format(due)}',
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
                  final minor = Money.parseMinor(v ?? '');
                  if (minor == null || minor <= 0) {
                    return 'Enter an amount above 0';
                  }
                  if (minor > due) {
                    return 'Cannot exceed ${Money.format(due)}';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PaymentMethod>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Payment method'),
                items: const [
                  DropdownMenuItem(
                      value: PaymentMethod.cash, child: Text('Cash')),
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: const Text('Record payment'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _methodLabel(PaymentMethod method) => switch (method) {
      PaymentMethod.cash => 'Cash',
      PaymentMethod.card => 'Card',
      PaymentMethod.bankTransfer => 'Bank transfer',
      PaymentMethod.cheque => 'Cheque',
      PaymentMethod.other => 'Other',
    };
