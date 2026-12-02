import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/barcode_scanner_sheet.dart';
import '../../core/widgets/common.dart';
import '../customers/customers_screen.dart';

final _sellableProductsProvider = StreamProvider<List<Product>>(
    (ref) => ref.watch(databaseProvider).watchProducts());

class NewSaleScreen extends ConsumerStatefulWidget {
  const NewSaleScreen({super.key});
  @override
  ConsumerState<NewSaleScreen> createState() => _NewSaleScreenState();
}

class _NewSaleScreenState extends ConsumerState<NewSaleScreen> {
  final Map<int, int> _qty = {}; // productId -> quantity
  final _paid = TextEditingController();
  int? _customerId;
  String _query = '';
  bool _saving = false;
  bool _paidEdited = false;

  @override
  void dispose() {
    _paid.dispose();
    super.dispose();
  }

  int _total(List<Product> products) => products.fold(
      0, (s, p) => s + p.priceMinor * (_qty[p.id] ?? 0));

  void _change(Product p, int delta) {
    final next = ((_qty[p.id] ?? 0) + delta).clamp(0, p.stockQty);
    setState(() {
      if (next == 0) {
        _qty.remove(p.id);
      } else {
        _qty[p.id] = next;
      }
    });
  }

  Future<void> _save(List<Product> products) async {
    final lines = [
      for (final p in products)
        if ((_qty[p.id] ?? 0) > 0) SaleLine(p, _qty[p.id]!),
    ];
    final total = _total(products);
    final paid =
        _paidEdited ? (Money.parseMinor(_paid.text) ?? -1) : total;
    if (lines.isEmpty) return;
    if (paid < 0 || paid > total) {
      _toast('Paid amount must be between 0 and ${Money.format(total)}');
      return;
    }
    if (paid < total && _customerId == null) {
      _toast('Choose a customer to sell on credit.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).createSale(
            customerId: _customerId,
            lines: lines,
            paidMinor: paid,
            dueDate: paid < total
                ? DateTime.now().add(const Duration(days: 14))
                : null,
          );
      if (mounted) context.pop();
    } on InsufficientStockException catch (e) {
      _toast(e.toString());
      setState(() => _saving = false);
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(_sellableProductsProvider).valueOrNull ?? const [];
    final customers = ref.watch(customerBalancesProvider).valueOrNull ?? const [];
    final visible = all
        .where((p) =>
            _query.isEmpty ||
            p.name.toLowerCase().contains(_query) ||
            p.sku.toLowerCase().contains(_query))
        .toList();
    final total = _total(all);
    final count = _qty.values.fold<int>(0, (a, b) => a + b);

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'New sale'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: DropdownButtonFormField<int?>(
                initialValue: _customerId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Customer'),
                items: [
                  const DropdownMenuItem(
                      value: null, child: Text('Walk-in customer')),
                  for (final c in customers)
                    DropdownMenuItem(
                        value: c.customer.id, child: Text(c.customer.name)),
                ],
                onChanged: (v) => setState(() => _customerId = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: TextField(
                decoration: InputDecoration(
                  labelText: 'Search products',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    tooltip: 'Scan barcode',
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final code = await scanBarcode(context);
                      if (code == null || !mounted) return;
                      final match = all
                          .where((p) =>
                              p.sku.toLowerCase() == code.toLowerCase())
                          .firstOrNull;
                      if (match == null) {
                        messenger.showSnackBar(
                          SnackBar(
                              content: Text('No product found for code $code.')),
                        );
                        return;
                      }
                      final cur = _qty[match.id] ?? 0;
                      if (cur >= match.stockQty) {
                        messenger.showSnackBar(
                          SnackBar(
                              content:
                                  Text('${match.name} is out of stock.')),
                        );
                        return;
                      }
                      setState(() {
                        _qty[match.id] = cur + 1;
                        if (!_paidEdited) {
                          _paid.text = (_total(all) / 100).toStringAsFixed(2);
                        }
                      });
                    },
                  ),
                ),
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? const EmptyState(
                      title: 'No products found',
                      message: 'Add products in Inventory first.')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final p = visible[i];
                        final q = _qty[p.id] ?? 0;
                        final out = p.stockQty == 0;
                        return TileCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                        '${Money.format(p.priceMinor)}  •  ${out ? 'Out of stock' : '${p.stockQty} in stock'}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: out
                                                ? AppColors.negative
                                                : AppColors.muted)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove one',
                                onPressed: q > 0 ? () => _change(p, -1) : null,
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              SizedBox(
                                width: 24,
                                child: Text('$q',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ),
                              IconButton(
                                tooltip: 'Add one',
                                onPressed:
                                    q < p.stockQty ? () => _change(p, 1) : null,
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              decoration: const BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text('$count items',
                          style: const TextStyle(color: Colors.white60)),
                      const Spacer(),
                      Text(Money.format(total),
                          style: AppTypography.number(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _paid,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: Colors.white),
                    onChanged: (_) => _paidEdited = true,
                    decoration: const InputDecoration(
                      labelText: 'Amount received (blank = paid in full)',
                      labelStyle: TextStyle(color: Colors.white54),
                      fillColor: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.lime,
                      foregroundColor: AppColors.ink,
                    ),
                    onPressed:
                        (count == 0 || _saving) ? null : () => _save(all),
                    child: const Text('Complete sale'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
