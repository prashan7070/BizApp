import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/barcode_scanner_sheet.dart';
import '../../core/widgets/common.dart';

final _inventoryQueryProvider = StateProvider<String>((ref) => '');

final _inventoryProvider = StreamProvider<List<Product>>((ref) =>
    ref.watch(databaseProvider).watchProducts(query: ref.watch(_inventoryQueryProvider)));

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(_inventoryProvider);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Inventory',
              trailing: CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add product',
                onPressed: () => _sheet(context, const _AddProductSheet()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Search by name or SKU',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) =>
                    ref.read(_inventoryQueryProvider.notifier).state = v,
              ),
            ),
            Expanded(
              child: products.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                    title: 'Couldn\'t load products',
                    message: 'Please close and reopen the app.'),
                data: (list) => list.isEmpty
                    ? EmptyState(
                        title: 'No products found',
                        message: 'Add what you sell to track stock and profit.',
                        actionLabel: 'Add product',
                        onAction: () =>
                            _sheet(context, const _AddProductSheet()),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _ProductTile(
                          product: list[i],
                          onTap: () =>
                              _sheet(context, _AdjustSheet(product: list[i])),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _sheet(BuildContext context, Widget child) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (_) => child,
    );

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product, required this.onTap});
  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final out = p.stockQty == 0;
    final low = p.stockQty <= p.reorderLevel;
    final margin = p.priceMinor == 0
        ? 0
        : ((p.priceMinor - p.costMinor) * 100 / p.priceMinor).round();
    return TileCard(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('${p.sku}  •  ${Money.format(p.priceMinor)}  •  $margin% margin',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          StatusChip(
            label: out ? 'Out' : '${p.stockQty} ${p.unit}',
            color: out
                ? AppColors.negative
                : low
                    ? AppColors.warning
                    : AppColors.positive,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _AdjustSheet extends ConsumerStatefulWidget {
  const _AdjustSheet({required this.product});
  final Product product;
  @override
  ConsumerState<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends ConsumerState<_AdjustSheet> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _apply(int sign) async {
    final n = int.tryParse(_qty.text.trim());
    if (n == null || n <= 0) {
      setState(() => _error = 'Enter a whole number above 0');
      return;
    }
    try {
      await ref.read(databaseProvider).adjustStock(widget.product, sign * n,
          note: _note.text.trim().isEmpty ? null : _note.text.trim());
      if (mounted) Navigator.of(context).pop();
    } on InsufficientStockException {
      setState(() => _error = 'You only have ${widget.product.stockQty} in stock');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.product.name,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            Text('Currently ${widget.product.stockQty} ${widget.product.unit}',
                style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: _qty,
              keyboardType: TextInputType.number,
              decoration:
                  InputDecoration(labelText: 'Quantity', errorText: _error),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration:
                  const InputDecoration(labelText: 'Reason (optional)'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed: () => _apply(-1),
                      child: const Text('Remove stock')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                      onPressed: () => _apply(1),
                      child: const Text('Add stock')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _AddProductSheet extends ConsumerStatefulWidget {
  const _AddProductSheet();
  @override
  ConsumerState<_AddProductSheet> createState() => _AddProductSheetState();
}

class _AddProductSheetState extends ConsumerState<_AddProductSheet> {
  final _form = GlobalKey<FormState>();
  final _sku = TextEditingController();
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _cost = TextEditingController();
  final _price = TextEditingController();
  final _stock = TextEditingController(text: '0');
  final _reorder = TextEditingController(text: '5');
  bool _saving = false;
  String? _skuError;

  @override
  void dispose() {
    for (final c in [_sku, _name, _category, _cost, _price, _stock, _reorder]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _money(String? v) =>
      Money.parseMinor(v ?? '') == null ? 'Enter an amount' : null;
  String? _whole(String? v) =>
      (int.tryParse((v ?? '').trim()) ?? -1) < 0 ? 'Enter a whole number' : null;

  Future<void> _save() async {
    setState(() => _skuError = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).addProduct(
            sku: _sku.text.trim(),
            name: _name.text.trim(),
            category:
                _category.text.trim().isEmpty ? null : _category.text.trim(),
            costMinor: Money.parseMinor(_cost.text)!,
            priceMinor: Money.parseMinor(_price.text)!,
            openingStock: int.parse(_stock.text.trim()),
            reorderLevel: int.parse(_reorder.text.trim()),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      // The only expected failure is a duplicate SKU (unique column).
      setState(() {
        _saving = false;
        _skuError = 'This SKU is already used';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;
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
              const Text('New product',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Product name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _sku,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'SKU',
                      errorText: _skuError,
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded,
                            size: 20),
                        tooltip: 'Scan barcode',
                        onPressed: () async {
                          final code = await scanBarcode(context);
                          if (code != null && mounted) {
                            _sku.text = code;
                          }
                        },
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter a SKU' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _category,
                    decoration:
                        const InputDecoration(labelText: 'Category'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _cost,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Cost price'),
                    validator: _money,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Selling price'),
                    validator: _money,
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _stock,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Opening stock'),
                    validator: _whole,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _reorder,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Reorder level'),
                    validator: _whole,
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save product'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
