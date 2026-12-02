import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../theme/app_colors.dart';
import 'security_service.dart';

/// Step-up authentication helper for sensitive actions (cancelling sales,
/// deleting records, exporting PDF/CSV, running payroll, changing PIN or
/// business/security settings).
///
/// Asks for strong biometrics if enabled, or falls back to the BizApp PIN.
Future<bool> requireAuth(
  BuildContext context,
  WidgetRef ref,
  String reason,
) async {
  final sec = ref.read(securityServiceProvider);
  final db = ref.read(databaseProvider);

  if (await sec.isBiometricEnabled()) {
    final valid = await sec.verifyBiometricKeyStillValid();
    if (!valid) {
      await db.audit('auth.biometric.disabled', 'security', null,
          detail: 'Biometrics changed on device');
    } else {
      final res = await sec.authenticateBiometric(reason: reason);
      if (res == BiometricPromptResult.success) {
        return true;
      }
    }
  }

  if (!context.mounted) return false;

  await sec.setSecureScreen(true);
  if (!context.mounted) return false;
  try {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (_) => _StepUpPinSheet(reason: reason),
    );
    return ok == true;
  } finally {
    await sec.setSecureScreen(false);
  }
}

class _StepUpPinSheet extends ConsumerStatefulWidget {
  const _StepUpPinSheet({required this.reason});
  final String reason;

  @override
  ConsumerState<_StepUpPinSheet> createState() => _StepUpPinSheetState();
}

class _StepUpPinSheetState extends ConsumerState<_StepUpPinSheet> {
  final _pin = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _pin.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Enter your BizApp PIN.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final sec = ref.read(securityServiceProvider);
    final db = ref.read(databaseProvider);
    final res = await sec.verifyPin(code);
    if (!mounted) return;
    if (res.ok) {
      Navigator.of(context).pop(true);
      return;
    }
    if (res.lockedFor != null) {
      await db.audit('auth.lockout', 'security', null, detail: widget.reason);
    } else {
      await db.audit('auth.fail', 'security', null, detail: widget.reason);
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _checking = false;
      _error = res.message;
      _pin.clear();
    });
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
            const Text(
              'Confirm it\'s you',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              widget.reason,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofocus: true,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'BizApp PIN',
                counterText: '',
                errorText: _error,
              ),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _checking
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _checking ? null : _verify,
                    child: const Text('Confirm'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
