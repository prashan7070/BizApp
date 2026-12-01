import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';
import 'purchases_logic.dart';

final _supplierQueryProvider = StateProvider<String>((ref) => '');

final _supplierBalancesProvider = StreamProvider<List<SupplierBalance>>(
  (ref) => ref
      .watch(databaseProvider)
      .watchSupplierBalances(query: ref.watch(_supplierQueryProvider)),
);

class SuppliersScreen extends ConsumerWidget {
  const SuppliersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_supplierBalancesProvider);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Suppliers',
              trailing: CircleIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add supplier',
                onPressed: () => showSupplierSheet(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Search by name, phone or email',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) =>
                    ref.read(_supplierQueryProvider.notifier).state = v,
              ),
            ),
            Expanded(
              child: data.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                  title: 'Couldn\'t load suppliers',
                  message: 'Please close and reopen the app.',
                ),
                data: (list) => list.isEmpty
                    ? EmptyState(
                        title: 'No suppliers found',
                        message:
                            'Add your suppliers to create purchase orders and track balances.',
                        actionLabel: 'Add supplier',
                        onAction: () => showSupplierSheet(context),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (_, i) => _SupplierTile(item: list[i]),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupplierTile extends StatelessWidget {
  const _SupplierTile({required this.item});
  final SupplierBalance item;

  @override
  Widget build(BuildContext context) {
    final s = item.supplier;
    final owes = item.dueMinor > 0;
    return TileCard(
      onTap: () => showSupplierSheet(context, existing: s),
      child: Row(
        children: [
          Avatar(name: s.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(s.phone ?? s.email ?? 'No contact details',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                owes ? Money.format(item.dueMinor, compact: true) : 'Settled',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: owes ? AppColors.negative : AppColors.positive,
                ),
              ),
              Text('${item.orderCount} orders',
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showSupplierSheet(BuildContext context, {Supplier? existing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SupplierSheet(existing: existing),
  );
}

class _SupplierSheet extends ConsumerStatefulWidget {
  const _SupplierSheet({this.existing});
  final Supplier? existing;

  @override
  ConsumerState<_SupplierSheet> createState() => _SupplierSheetState();
}

class _SupplierSheetState extends ConsumerState<_SupplierSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _name = TextEditingController(text: s?.name ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _email = TextEditingController(text: s?.email ?? '');
    _address = TextEditingController(text: s?.address ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final db = ref.read(databaseProvider);
    final existing = widget.existing;
    if (existing == null) {
      await db.addSupplier(
        name: _name.text.trim(),
        phone: clean(_phone),
        email: clean(_email),
        address: clean(_address),
      );
    } else {
      await db.updateSupplier(
        id: existing.id,
        name: _name.text.trim(),
        phone: clean(_phone),
        email: clean(_email),
        address: clean(_address),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        MediaQuery.viewInsetsOf(context).bottom +
        20;
    final editing = widget.existing != null;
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
                editing ? 'Edit supplier' : 'New supplier',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Supplier name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Phone (optional)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Email (optional)'),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  return t.contains('@') && t.contains('.')
                      ? null
                      : 'Enter a valid email';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(labelText: 'Address (optional)'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(editing ? 'Save changes' : 'Save supplier'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
