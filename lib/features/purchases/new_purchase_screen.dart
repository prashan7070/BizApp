import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'purchases_logic.dart';
import 'suppliers_screen.dart';

final _poSuppliersProvider = StreamProvider<List<Supplier>>(
  (ref) => ref.watch(databaseProvider).watchSuppliers(),
);

final _poProductsProvider = StreamProvider<List<Product>>(
  (ref) => ref.watch(databaseProvider).watchProducts(),
);

class NewPurchaseScreen extends ConsumerStatefulWidget {
  const NewPurchaseScreen({super.key, this.initialProductId});

  final int? initialProductId;

  @override
  ConsumerState<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _NewPurchaseScreenState extends ConsumerState<NewPurchaseScreen> {
  int? _supplierId;
  DateTime? _expectedDate;
  String _query = '';
  final Map<int, int> _qty = {};
  final Map<int, int> _costMinor = {};
  final Map<int, TextEditingController> _costCtrls = {};
  bool _prefilled = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _costCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _costCtrlFor(Product p) {
    return _costCtrls.putIfAbsent(
      p.id,
      () => TextEditingController(
        text: ((_costMinor[p.id] ?? p.costMinor) / 100).toStringAsFixed(2),
      ),
    );
  }

  void _maybePrefill(List<Product> all) {
    if (_prefilled || widget.initialProductId == null) return;
    final match =
        all.where((p) => p.id == widget.initialProductId).firstOrNull;
    if (match != null) {
      final targetQty =
          ((match.reorderLevel * 2) - match.stockQty).clamp(1, 50);
      _qty[match.id] = targetQty;
      _costMinor[match.id] = match.costMinor;
    }
    _prefilled = true;
  }

  List<PurchaseLine> _buildLines(List<Product> all) {
    final byId = {for (final p in all) p.id: p};
    return [
      for (final e in _qty.entries)
        if (e.value > 0 && byId[e.key] != null)
          PurchaseLine(
            product: byId[e.key]!,
            qty: e.value,
            unitCostMinor: _costMinor[e.key] ?? byId[e.key]!.costMinor,
          ),
    ];
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expectedDate ?? now.add(const Duration(days: 3)),
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _expectedDate = picked);
    }
  }

  Future<void> _save(List<Product> all, PurchaseStatus status) async {
    if (_supplierId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a supplier first.')),
      );
      return;
    }
    final lines = _buildLines(all);
    if (lines.isEmpty) return;

    for (final line in lines) {
      if (line.unitCostMinor <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Enter a valid unit cost for ${line.product.name}.'),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).createPurchaseOrder(
            supplierId: _supplierId!,
            lines: lines,
            status: status,
            expectedDate: _expectedDate,
          );
      if (!mounted) return;
      context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save the purchase order. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final suppliersAsync = ref.watch(_poSuppliersProvider);
    final productsAsync = ref.watch(_poProductsProvider);

    final suppliers = suppliersAsync.valueOrNull ?? const <Supplier>[];
    final all = productsAsync.valueOrNull ?? const <Product>[];
    _maybePrefill(all);

    if (_supplierId == null && suppliers.isNotEmpty) {
      _supplierId = suppliers.first.id;
    }

    final q = _query.trim().toLowerCase();
    final shown = all
        .where((p) =>
            q.isEmpty ||
            p.name.toLowerCase().contains(q) ||
            p.sku.toLowerCase().contains(q))
        .toList();

    final lines = _buildLines(all);
    final total = calculatePurchaseTotalMinor(lines);

    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'New purchase order'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: suppliersAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, __) => const Text('Could not load suppliers'),
                data: (list) => list.isEmpty
                    ? TileCard(
                        onTap: () => showSupplierSheet(context),
                        child: const Row(
                          children: [
                            Icon(Icons.add_circle_outline_rounded),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text('Add a supplier first to continue',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      )
                    : DropdownButtonFormField<int>(
                        initialValue: _supplierId,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Supplier'),
                        items: [
                          for (final s in list)
                            DropdownMenuItem(value: s.id, child: Text(s.name)),
                        ],
                        onChanged: (v) => setState(() => _supplierId = v),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Search products',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _pickDate,
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppColors.tile,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.event_rounded,
                              size: 18, color: AppColors.muted),
                          const SizedBox(width: 6),
                          Text(
                            _expectedDate == null
                                ? 'Due date'
                                : DateFormat('MMM d').format(_expectedDate!),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: productsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load products',
                  message: 'Please close and reopen the app.',
                ),
                data: (_) => shown.isEmpty
                    ? const EmptyState(
                        title: 'No matching products',
                        message:
                            'Try another search term or add products in Inventory.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final p = shown[i];
                          final count = _qty[p.id] ?? 0;
                          final cost = _costMinor[p.id] ?? p.costMinor;
                          return TileCard(
                            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(p.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600)),
                                          Text(
                                            'Cost ${Money.format(cost)}  •  ${p.stockQty} in stock',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (count > 0) ...[
                                      IconButton(
                                        icon: const Icon(
                                            Icons.remove_circle_outline),
                                        onPressed: () => setState(
                                            () => _qty[p.id] = count - 1),
                                      ),
                                      Text('$count',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 16)),
                                    ],
                                    IconButton(
                                      icon: const Icon(
                                          Icons.add_circle_rounded),
                                      onPressed: () => setState(() {
                                        _costMinor.putIfAbsent(
                                            p.id, () => p.costMinor);
                                        _qty[p.id] = count + 1;
                                      }),
                                    ),
                                  ],
                                ),
                                if (count > 0) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Text('Unit cost:',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted)),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 120,
                                        child: TextField(
                                          controller: _costCtrlFor(p),
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            fillColor: Colors.white,
                                          ),
                                          onChanged: (v) {
                                            final parsed = Money.parseMinor(v);
                                            if (parsed != null) {
                                              setState(() =>
                                                  _costMinor[p.id] = parsed);
                                            }
                                          },
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        Money.format(cost * count),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              decoration: const BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${lines.length} ${lines.length == 1 ? 'item' : 'items'}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        Text(
                          Money.format(total),
                          style: AppTypography.number(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white24),
                            ),
                            onPressed: (lines.isEmpty || _saving)
                                ? null
                                : () => _save(all, PurchaseStatus.draft),
                            child: const Text('Save draft'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.lime,
                              foregroundColor: AppColors.ink,
                            ),
                            onPressed: (lines.isEmpty || _saving)
                                ? null
                                : () => _save(all, PurchaseStatus.ordered),
                            child: const Text('Place order'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
