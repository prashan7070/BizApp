import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../../core/security/lock_controller.dart';
import '../../core/security/security_service.dart';
import '../../core/security/step_up_auth.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  BiometricDescriptor _bioDesc = const BiometricDescriptor(
    capability: BiometricCapability.unavailable,
    label: 'Biometrics',
    icon: Icons.fingerprint,
  );
  bool _bioOn = false;
  AutoLockDelay _autoLock = AutoLockDelay.immediate;

  @override
  void initState() {
    super.initState();
    ref.read(securityServiceProvider).setSecureScreen(true);
    _load();
  }

  @override
  void dispose() {
    ref.read(securityServiceProvider).setSecureScreen(false);
    super.dispose();
  }

  Future<void> _load() async {
    final s = ref.read(securityServiceProvider);
    final desc = await s.describeBiometrics();
    final on = await s.isBiometricEnabled();
    final delay = await s.getAutoLockDelay();
    if (mounted) {
      setState(() {
        _bioDesc = desc;
        _bioOn = on;
        _autoLock = delay;
      });
    }
  }

  Future<void> _toggleBio(bool value) async {
    final s = ref.read(securityServiceProvider);
    final db = ref.read(databaseProvider);
    if (value) {
      final res = await s.authenticateBiometric(
        reason: 'Enable ${_bioDesc.label} for BizApp',
      );
      if (res != BiometricPromptResult.success) return;
      await s.setBiometricEnabled(true);
      await db.audit('auth.biometric.enabled', 'security', null,
          detail: _bioDesc.label);
    } else {
      final ok = await requireAuth(
        context,
        ref,
        'Confirm to turn off ${_bioDesc.label} unlock',
      );
      if (!ok) return;
      await s.setBiometricEnabled(false);
      await db.audit('auth.biometric.disabled', 'security', null,
          detail: 'Disabled in Settings');
    }
    if (mounted) setState(() => _bioOn = value);
  }

  Future<void> _changeAutoLock(AutoLockDelay? delay) async {
    if (delay == null || delay == _autoLock) return;
    final ok = await requireAuth(
      context,
      ref,
      'Confirm to change auto-lock timing',
    );
    if (!ok) return;
    await ref.read(securityServiceProvider).setAutoLockDelay(delay);
    if (mounted) setState(() => _autoLock = delay);
  }

  Future<void> _changePin() async {
    final ok = await requireAuth(context, ref, 'Confirm before changing PIN');
    if (!ok || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ChangePinSheet(),
    );
  }

  Future<void> _logout() async {
    final ok = await requireAuth(
      context,
      ref,
      'Confirm before logging out',
    );
    if (!ok || !mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'Your current account and data stay safely saved on this phone. '
          'You can create a new account or sign back in anytime with your PIN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.ink,
              foregroundColor: Colors.white,
            ),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final biz = await ref.read(databaseProvider).getBusinessSettings();
    await ref
        .read(securityServiceProvider)
        .logoutSession(label: biz?.businessName);
    if (!mounted) return;
    context.go('/home');
    ref.read(lockProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final cap = _bioDesc.capability;

    return AppScaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            const ScreenHeader(title: 'Settings'),
            const SizedBox(height: 8),
            if (cap != BiometricCapability.unavailable) ...[
              TileCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Unlock with ${_bioDesc.label}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          const Text(
                            'Anyone enrolled on this phone can unlock BizApp. Your PIN always works.',
                            style:
                                TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _bioOn,
                      onChanged: cap == BiometricCapability.available
                          ? _toggleBio
                          : null,
                    ),
                  ],
                ),
              ),
              if (cap == BiometricCapability.notEnrolled)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Set up a fingerprint or face unlock in your phone settings first.',
                          style:
                              TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(securityServiceProvider)
                            .openSecuritySettings(),
                        child: const Text('Open settings'),
                      ),
                    ],
                  ),
                ),
              if (cap == BiometricCapability.weakOnly)
                const Padding(
                  padding: EdgeInsets.only(top: 6, left: 6),
                  child: Text(
                    'Only strong biometrics (Class 3) are accepted. Weak face unlock cannot be used.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
              const SizedBox(height: 10),
            ],
            TileCard(
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Dark mode',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          'Switch between light and dark appearance.',
                          style:
                              TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: ref.watch(themeModeProvider) == ThemeMode.dark,
                    onChanged: (v) async {
                      ref.read(themeModeProvider.notifier).state =
                          v ? ThemeMode.dark : ThemeMode.light;
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('dark_mode_v1', v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Auto-lock after leaving',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text('Lock BizApp when you switch apps.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  DropdownButton<AutoLockDelay>(
                    value: _autoLock,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final d in AutoLockDelay.values)
                        DropdownMenuItem(value: d, child: Text(d.label)),
                    ],
                    onChanged: _changeAutoLock,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              onTap: _changePin,
              child: const Row(
                children: [
                  Expanded(
                    child: Text('Change PIN',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              onTap: () => context.push('/settings/business'),
              child: const Row(
                children: [
                  Expanded(
                    child: Text('Business profile',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              onTap: () => context.push('/audit'),
              child: const Row(
                children: [
                  Expanded(
                    child: Text('Activity log',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              onTap: () {
                ref.read(lockProvider.notifier).lock();
                context.pop();
              },
              child: const Row(
                children: [
                  Expanded(
                    child: Text('Lock app now',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.lock_outline_rounded),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TileCard(
              onTap: _logout,
              child: const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Log out',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.negative,
                      ),
                    ),
                  ),
                  Icon(Icons.logout_rounded, color: AppColors.negative),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Your business data is encrypted on this phone with a key held '
              'in the secure hardware keystore. Screenshots are blocked on '
              'the lock screen and security settings.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangePinSheet extends ConsumerStatefulWidget {
  const _ChangePinSheet();

  @override
  ConsumerState<_ChangePinSheet> createState() => _ChangePinSheetState();
}

class _ChangePinSheetState extends ConsumerState<_ChangePinSheet> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    await ref.read(securityServiceProvider).setPin(_pin.text.trim());
    await ref.read(databaseProvider).audit('auth.pin.changed', 'security', null,
        detail: 'PIN updated in Settings');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PIN updated.')),
      );
      Navigator.of(context).pop();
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Change PIN',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                    labelText: 'New 6-digit PIN', counterText: ''),
                validator: (v) =>
                    (v == null || v.length != 6) ? 'Enter 6 digits' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                    labelText: 'Confirm new PIN', counterText: ''),
                validator: (v) =>
                    v != _pin.text ? 'PINs do not match' : null,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save PIN'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
