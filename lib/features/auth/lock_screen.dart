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
  bool _showBioOffer = false;
  bool _enablingBio = false;
  bool _loggedOut = false;
  List<SavedAccount> _savedAccounts = const [];
  SavedAccount? _signingInAccount;
  BiometricDescriptor _bioDesc = const BiometricDescriptor(
    capability: BiometricCapability.unavailable,
    label: 'Biometrics',
    icon: Icons.fingerprint,
  );
  late final AnimationController _shake;

  bool get _setup =>
      ref.read(lockProvider) == LockStatus.needsSetup &&
      _signingInAccount == null;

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
    final loggedOut = await SecurityService.isLoggedOut();
    final accounts = loggedOut
        ? await SecurityService.listSavedAccounts()
        : const <SavedAccount>[];
    if (!mounted) return;
    setState(() {
      _bioDesc = desc;
      _loggedOut = loggedOut;
      _savedAccounts = accounts;
    });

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

  Future<void> _finishUnlock({bool enableBio = false}) async {
    if (enableBio) {
      setState(() => _enablingBio = true);
      final sec = ref.read(securityServiceProvider);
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
    }
    if (!mounted) return;
    setState(() {
      _showBioOffer = false;
      _enablingBio = false;
      _busy = false;
    });
    ref.read(lockProvider.notifier).unlock();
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
        if (_loggedOut) {
          final newId = 'acc_${DateTime.now().millisecondsSinceEpoch}';
          await ref.read(switchAccountProvider)(newId);
          if (!mounted) return;
          final newSec = ref.read(securityServiceProvider);
          await newSec.setPin(_pin);
          await SecurityService.setActiveAccount(
            newId,
            label: 'Account ${_savedAccounts.length + 1}',
          );
          await ref.read(databaseProvider).audit(
                'auth.pin.changed',
                'security',
                null,
                detail: 'Initial PIN created',
              );
        } else {
          await sec.setPin(_pin);
          await SecurityService.setActiveAccount(
            sec.accountId,
            label: 'My Business',
          );
          await db.audit('auth.pin.changed', 'security', null,
              detail: 'Initial PIN created');
        }
        if (!mounted) return;
        if (_bioDesc.capability == BiometricCapability.available) {
          setState(() {
            _showBioOffer = true;
            _busy = false;
          });
          return;
        }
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

    if (_signingInAccount != null) {
      final target = _signingInAccount!;
      final targetSec = sec.scoped(target.id);
      final result = await targetSec.verifyPin(_pin);
      if (!mounted) return;
      if (result.ok) {
        await ref.read(switchAccountProvider)(target.id);
        if (!mounted) return;
        await ref
            .read(databaseProvider)
            .audit('auth.unlock.pin', 'security', null);
        if (!mounted) return;
        ref.read(lockProvider.notifier).unlock();
        return;
      }
      if (result.lockedFor != null) {
        ref.read(lockProvider.notifier).markLockedOut();
      }
      HapticFeedback.heavyImpact();
      _triggerShake();
      setState(() {
        _error = result.message;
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
    final isSetupMode =
        ref.watch(lockProvider) == LockStatus.needsSetup &&
            _signingInAccount == null;
    final title = isSetupMode
        ? (_firstEntry == null ? 'Create your PIN' : 'Confirm your PIN')
        : (_signingInAccount != null
            ? _signingInAccount!.label
            : 'Welcome back');
    final subtitle = isSetupMode
        ? 'Choose a $_len-digit PIN to protect your business data.'
        : 'Enter your PIN to unlock BizApp.';

    return AppScaffold(
      strongBackground: true,
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: AppTypography.heading(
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
                      return Transform.translate(
                          offset: Offset(dx, 0), child: child);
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
                              color: i < _pin.length
                                  ? AppColors.ink
                                  : AppColors.line,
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
                    onBio:
                        (!isSetupMode && _signingInAccount == null && _bioAvailable)
                            ? _tryBiometric
                            : null,
                  ),
                  if (_loggedOut && _savedAccounts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: TextButton(
                        onPressed: _busy
                            ? null
                            : () {
                                if (_signingInAccount != null) {
                                  setState(() {
                                    _signingInAccount = null;
                                    _pin = '';
                                    _firstEntry = null;
                                    _error = null;
                                  });
                                } else {
                                  _pickExistingAccount();
                                }
                              },
                        child: Text(
                          _signingInAccount != null
                              ? 'Create a new account instead'
                              : 'Sign in with existing PIN',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
          if (_showBioOffer)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: AppColors.bg,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      20,
                      24,
                      20,
                      MediaQuery.viewPaddingOf(context).bottom + 20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unlock faster with ${_bioDesc.label}?',
                          style: AppTypography.heading(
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
                                onPressed: _enablingBio
                                    ? null
                                    : () => _finishUnlock(enableBio: false),
                                child: const Text('Not now'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: _enablingBio
                                    ? null
                                    : () => _finishUnlock(enableBio: true),
                                child: const Text('Enable'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _pickExistingAccount() {
    if (_savedAccounts.length == 1) {
      setState(() {
        _signingInAccount = _savedAccounts.first;
        _pin = '';
        _firstEntry = null;
        _error = null;
      });
      return;
    }
    setState(() {
      _signingInAccount = _savedAccounts.last;
      _pin = '';
      _firstEntry = null;
      _error = null;
    });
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
