import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';

class BusinessProfileScreen extends ConsumerStatefulWidget {
  const BusinessProfileScreen({super.key});

  @override
  ConsumerState<BusinessProfileScreen> createState() =>
      _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends ConsumerState<BusinessProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _taxId = TextEditingController();
  final _currency = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final biz = await ref.read(databaseProvider).getBusinessSettings();
    if (!mounted) return;
    _name.text = biz?.businessName ?? 'My Business';
    _address.text = biz?.address ?? '';
    _phone.text = biz?.phone ?? '';
    _taxId.text = biz?.taxId ?? '';
    _currency.text = biz?.currencySymbol ?? 'Rs';
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _taxId.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final authed = await requireAuth(
      context,
      ref,
      'Confirm to save business profile',
    );
    if (!authed || !mounted) return;
    setState(() => _saving = true);
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await ref.read(databaseProvider).saveBusinessSettings(
            businessName: _name.text.trim(),
            address: clean(_address),
            phone: clean(_phone),
            taxId: clean(_taxId),
            currencySymbol: _currency.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business profile saved.')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save profile. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Business profile'),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      child: Form(
                        key: _form,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                  labelText: 'Business name'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Enter a business name'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _currency,
                              decoration: const InputDecoration(
                                labelText: 'Currency symbol (e.g. Rs, \$, LKR)',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Enter a currency symbol'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                  labelText: 'Phone (optional)'),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _address,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                  labelText: 'Address (optional)'),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _taxId,
                              decoration: const InputDecoration(
                                  labelText: 'Tax / VAT ID (optional)'),
                            ),
                            const SizedBox(height: 24),
                            FilledButton(
                              onPressed: _saving ? null : _save,
                              child: const Text('Save profile'),
                            ),
                          ],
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
