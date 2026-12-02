import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/security/lock_controller.dart';
import '../../core/security/security_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_background.dart';

/// Handles both first-time PIN creation and everyday unlock.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  static const _len = 6;
  String _pin = '';
  String? _firstEntry; // during setup
  String? _error;
  bool _busy = false;
  bool _bioAvailable = false;
  BiometricDescriptor _bioDesc = const BiometricDescriptor(
    capability: BiometricCapability.unavailable,
    label: 'Biometrics',
    icon: Icons.fingerprint,
  );
  late final AnimationController _shake;

  bool get _setup => ref.read(lockProvider) == LockStatus.needsSetup;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _initBiometrics());
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _triggerShake() {
    if (!MediaQuery.disableAnimationsOf(context)) {
      _shake.forward(from: 0);
    }
  }

  Future<void> _initBiometrics() async {
    final sec = ref.read(securityServiceProvider);
    final desc = await sec.describeBiometrics();
    if (!mounted) return;
    setState(() => _bioDesc = desc);

    if (_setup) return;

    final wasEnabled = await sec.isBiometricEnabled();
    if (!wasEnabled) return;

    final stillValid = await sec.verifyBiometricKeyStillValid();
    if (!mounted) return;
    if (!stillValid) {
      await ref.read(databaseProvider).audit(
            'auth.biometric.disabled',
            'security',
            null,
            detail: 'Biometrics changed on device',
          );
      if (!mounted) return;
      setState(() {
        _bioAvailable = false;
        _error =
            'Your phone\'s fingerprints or face changed, so biometric unlock was turned off. Enter your PIN.';
      });
      return;
    }

    if (desc.capability == BiometricCapability.available) {
      setState(() => _bioAvailable = true);
      await _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    if (_setup) return;
    final sec = ref.read(securityServiceProvider);
    ref.read(lockProvider.notifier).beginUnlocking();
    final res = await sec.authenticateBiometric(
      reason: 'Unlock BizApp with ${_bioDesc.label}',
    );
    if (!mounted) return;

    switch (res) {
      case BiometricPromptResult.success:
        await ref.read(databaseProvider).audit(
              'auth.unlock.biometric',
              'security',
              null,
              detail: _bioDesc.label,
            );
        ref.read(lockProvider.notifier).unlock();
      case BiometricPromptResult.cancelled:
        ref.read(lockProvider.notifier).cancelUnlocking();
      case BiometricPromptResult.lockedOutTemp:
        ref.read(lockProvider.notifier).cancelUnlocking();
        setState(() =>
            _error = 'Biometrics are paused by your phone for a moment. Use your PIN.');
      case BiometricPromptResult.lockedOutPerm:
        ref.read(lockProvider.notifier).cancelUnlocking();
        setState(() => _error =
            'Biometrics are locked on this phone. Enter your BizApp PIN.');
      case BiometricPromptResult.invalidated:
        ref.read(lockProvider.notifier).cancelUnlocking();
        await ref.read(databaseProvider).audit(
              'auth.biometric.disabled',
              'security',
              null,
              detail: 'Biometrics changed on device',
            );
        setState(() {
          _bioAvailable = false;
          _error =
              'Your phone\'s fingerprints or face changed, so biometric unlock was turned off. Enter your PIN.';
        });
      case BiometricPromptResult.error:
        ref.read(lockProvider.notifier).cancelUnlocking();
    }
  }

  void _tap(String d) {
    if (_busy || _pin.length >= _len) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length == _len) _submit();
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _offerBiometricsAfterSetup() async {
    if (_bioDesc.capability != BiometricCapability.available) return;
    final sec = ref.read(securityServiceProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom + 20;
        var enabling = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unlock faster with ${_bioDesc.label}?',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Anyone with a fingerprint or face saved on this phone can unlock BizApp. Your PIN always works as a backup.',
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: enabling
                            ? null
                            : () => Navigator.of(ctx).pop(),
                        child: const Text('Not now'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: enabling
                            ? null
                            : () async {
                                setSheetState(() => enabling = true);
                                final res = await sec.authenticateBiometric(
                                  reason: 'Enable ${_bioDesc.label} for BizApp',
                                );
                                if (res == BiometricPromptResult.success) {
                                  await sec.setBiometricEnabled(true);
                                  await ref.read(databaseProvider).audit(
                                        'auth.biometric.enabled',
                                        'security',
                                        null,
                                        detail: _bioDesc.label,
                                      );
                                }
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                        child: const Text('Enable'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submit() async {
    final sec = ref.read(securityServiceProvider);
    final db = ref.read(databaseProvider);
    setState(() => _busy = true);

    if (_setup) {
      if (_firstEntry == null) {
        setState(() {
          _firstEntry = _pin;
          _pin = '';
          _busy = false;
        });
        return;
      }
      if (_firstEntry == _pin) {
        await sec.setPin(_pin);
        await db.audit('auth.pin.changed', 'security', null,
            detail: 'Initial PIN created');
        if (!mounted) return;
        await _offerBiometricsAfterSetup();
        if (!mounted) return;
        ref.read(lockProvider.notifier).unlock();
        return;
      }
      setState(() {
        _error = 'The two PINs didn\'t match. Let\'s start again.';
        _firstEntry = null;
        _pin = '';
        _busy = false;
      });
      return;
    }

    final result = await sec.verifyPin(_pin);
    if (!mounted) return;
    if (result.ok) {
      await db.audit('auth.unlock.pin', 'security', null);
      if (!mounted) return;
      ref.read(lockProvider.notifier).unlock();
      return;
    }
    if (result.lockedFor != null) {
      await db.audit('auth.lockout', 'security', null);
      ref.read(lockProvider.notifier).markLockedOut();
    } else {
      await db.audit('auth.fail', 'security', null);
    }
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    _triggerShake();
    setState(() {
      _error = result.message;
      _pin = '';
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final setup = ref.watch(lockProvider) == LockStatus.needsSetup;
    final title = setup
        ? (_firstEntry == null ? 'Create your PIN' : 'Confirm your PIN')
        : 'Welcome back';
    final subtitle = setup
        ? 'Choose a $_len-digit PIN to protect your business data.'
        : 'Enter your PIN to unlock BizApp.';

    return AppScaffold(
      strongBackground: true,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(flex: 2),
              Text(title,
                  style: const TextStyle(
                      fontSize: 30, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 32),
              AnimatedBuilder(
                animation: _shake,
                builder: (_, child) {
                  final dx = math.sin(_shake.value * math.pi * 4) * 10;
                  return Transform.translate(offset: Offset(dx, 0), child: child);
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _len; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        margin: const EdgeInsets.symmetric(horizontal: 7),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              i < _pin.length ? AppColors.ink : AppColors.line,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 54,
                child: Center(
                  child: Text(
                    _error ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppColors.negative, fontSize: 13),
                  ),
                ),
              ),
              const Spacer(),
              _Keypad(
                onDigit: _tap,
                onBack: _back,
                bioIcon: _bioDesc.icon,
                bioLabel: 'Use ${_bioDesc.label}',
                onBio: (!setup && _bioAvailable) ? _tryBiometric : null,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onBack,
    required this.bioIcon,
    required this.bioLabel,
    this.onBio,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBack;
  final IconData bioIcon;
  final String bioLabel;
  final VoidCallback? onBio;

  @override
  Widget build(BuildContext context) {
    Widget key(String label, {VoidCallback? onTap, IconData? icon, String? tip}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: AspectRatio(
            aspectRatio: 1.5,
            child: onTap == null
                ? const SizedBox.shrink()
                : Material(
                    color: icon == null ? AppColors.tile : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: onTap,
                      child: Center(
                        child: icon != null
                            ? Icon(icon, semanticLabel: tip)
                            : Text(label,
                                style: AppTypography.number(
                                    fontSize: 26, fontWeight: FontWeight.w500)),
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    Widget row(List<String> d) => Row(
          children: [for (final x in d) key(x, onTap: () => onDigit(x))],
        );

    return Column(
      children: [
        row(['1', '2', '3']),
        row(['4', '5', '6']),
        row(['7', '8', '9']),
        Row(children: [
          key('', onTap: onBio, icon: bioIcon, tip: bioLabel),
          key('0', onTap: () => onDigit('0')),
          key('', onTap: onBack, icon: Icons.backspace_outlined, tip: 'Delete'),
        ]),
      ],
    );
  }
}
