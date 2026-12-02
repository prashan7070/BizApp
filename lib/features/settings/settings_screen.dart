import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/security/lock_controller.dart';
import '../../core/security/security_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _bioAvailable = false;
  bool _bioOn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = ref.read(securityServiceProvider);
    final available = await s.canUseBiometrics();
    final on = await s.isBiometricEnabled();
    if (mounted) {
      setState(() {
        _bioAvailable = available;
        _bioOn = on;
      });
    }
  }

  Future<void> _toggleBio(bool value) async {
    final s = ref.read(securityServiceProvider);
    // Prove it's really the owner before turning biometrics on.
    if (value &&
        await s.authenticateBiometric() != BiometricPromptResult.success) {
      return;
    }
    await s.setBiometricEnabled(value);
    if (mounted) setState(() => _bioOn = value);
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            const ScreenHeader(title: 'Settings'),
            const SizedBox(height: 8),
            TileCard(
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Unlock with fingerprint / face',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text('Your PIN always works as a backup.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _bioOn,
                    onChanged: _bioAvailable ? _toggleBio : null,
                  ),
                ],
              ),
            ),
            if (!_bioAvailable)
              const Padding(
                padding: EdgeInsets.only(top: 6, left: 6),
                child: Text(
                    'Set up a fingerprint or face unlock in your phone settings first.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
            const SizedBox(height: 24),
            const Text(
              'Your business data is encrypted on this phone with a key held '
              'in the secure hardware keystore. The app locks itself whenever '
              'you leave it.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
