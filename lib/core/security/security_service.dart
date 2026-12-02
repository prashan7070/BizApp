import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/error_codes.dart' as auth_error;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PinCheck {
  const PinCheck({required this.ok, this.lockedFor, this.attemptsLeft = 0});
  final bool ok;
  final Duration? lockedFor;
  final int attemptsLeft;

  String get message {
    if (ok) return '';
    if (lockedFor != null) {
      final s = lockedFor!.inSeconds;
      return s >= 60
          ? 'Too many tries. Please wait ${(s / 60).ceil()} min and try again.'
          : 'Too many tries. Please wait $s seconds and try again.';
    }
    return 'That PIN doesn\'t match. $attemptsLeft '
        '${attemptsLeft == 1 ? 'try' : 'tries'} left.';
  }
}

enum BiometricCapability { available, notEnrolled, weakOnly, unavailable }

enum BiometricPromptResult {
  success,
  cancelled,
  lockedOutTemp,
  lockedOutPerm,
  invalidated,
  error,
}

enum AutoLockDelay {
  immediate(Duration.zero, 'Immediately'),
  seconds30(Duration(seconds: 30), '30 seconds'),
  minute1(Duration(minutes: 1), '1 minute'),
  minutes5(Duration(minutes: 5), '5 minutes');

  const AutoLockDelay(this.duration, this.label);
  final Duration duration;
  final String label;
}

class BiometricDescriptor {
  const BiometricDescriptor({
    required this.capability,
    required this.label,
    required this.icon,
  });

  final BiometricCapability capability;
  final String label;
  final IconData icon;
}

/// Everything security related lives here:
///  * the 256-bit database key (random, stored in Keystore / Keychain)
///  * the app PIN (never stored; only a salted PBKDF2 hash)
///  * brute-force lockout with growing delays
///  * Class-3 strong biometric unlock + enrollment invalidation check
///  * configurable auto-lock & FLAG_SECURE control
class SavedAccount {
  const SavedAccount({required this.id, required this.label});
  final String id;
  final String label;
}

class SecurityService {
  SecurityService({
    FlutterSecureStorage? storage,
    LocalAuthentication? auth,
    MethodChannel? channel,
    this.accountId = 'default',
  })  : _store = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
        _auth = auth ?? LocalAuthentication(),
        _channel = channel ?? const MethodChannel('com.bizapp.bizapp/security');

  final FlutterSecureStorage _store;
  final LocalAuthentication _auth;
  final MethodChannel _channel;
  final String accountId;

  String _k(String base) =>
      accountId == 'default' ? base : '${accountId}_$base';

  SecurityService scoped(String newAccountId) => SecurityService(
        storage: _store,
        auth: _auth,
        channel: _channel,
        accountId: newAccountId,
      );

  static const _kDbKey = 'db_key_v1';
  static const _kPinHash = 'pin_hash_v1';
  static const _kPinSalt = 'pin_salt_v1';
  static const _kFails = 'pin_fails_v1';
  static const _kLockUntil = 'pin_lock_until_v1';
  static const _kBio = 'bio_enabled_v1';
  static const _kAutoLock = 'auto_lock_v1';
  static const _kOnboardingDone = 'onboarding_done_v1';
  static const _kActiveAccount = 'active_account_v1';
  static const _kLoggedOut = 'logged_out_v1';
  static const _kAccounts = 'saved_accounts_v1';

  static const maxFreeAttempts = 5;
  bool _promptInFlight = false;

  final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 150000,
    bits: 256,
  );

  // --- multi-account session helpers (non-sensitive IDs/labels only) --------
  static Future<String> getActiveAccountId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kActiveAccount) ?? 'default';
  }

  static Future<bool> isLoggedOut() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kLoggedOut) ?? false;
  }

  static Future<void> setActiveAccount(String id, {String? label}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kActiveAccount, id);
    await prefs.setBool(_kLoggedOut, false);
    if (label != null && label.trim().isNotEmpty) {
      await registerAccount(id, label.trim());
    }
  }

  static Future<void> registerAccount(String id, String label) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kAccounts) ?? <String>[];
    final cleanLabel = label.replaceAll('|', ' ').trim();
    final updated = <String>[
      for (final item in list)
        if (!item.startsWith('$id|')) item,
      '$id|${cleanLabel.isEmpty ? 'Account' : cleanLabel}',
    ];
    await prefs.setStringList(_kAccounts, updated);
  }

  static Future<List<SavedAccount>> listSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kAccounts) ?? const <String>[];
    final out = <SavedAccount>[];
    for (final raw in list) {
      final sep = raw.indexOf('|');
      if (sep <= 0) continue;
      out.add(SavedAccount(
        id: raw.substring(0, sep),
        label: raw.substring(sep + 1),
      ));
    }
    return out;
  }

  Future<void> logoutSession({String? label}) async {
    final existing = await listSavedAccounts();
    final fallbackLabel = 'Account ${existing.length + 1}';
    await registerAccount(
      accountId,
      (label != null && label.trim().isNotEmpty) ? label.trim() : fallbackLabel,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kLoggedOut, true);
    await prefs.remove(_kOnboardingDone);
  }

  // --- database key --------------------------------------------------------
  Future<String> getOrCreateDbKey() async {
    var key = await _store.read(key: _k(_kDbKey));
    if (key == null) {
      key = _randomBytes(32)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await _store.write(key: _k(_kDbKey), value: key);
    }
    return key;
  }

  // --- onboarding ----------------------------------------------------------
  Future<bool> isOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kOnboardingDone) == true) return true;
    // Backwards compatibility for installs that wrote the flag earlier.
    return (await _store.read(key: _kOnboardingDone)) == '1';
  }

  Future<void> setOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboardingDone, true);
  }

  /// Clears PIN, lockout, biometric preference, and onboarding state so the
  /// user can start fresh with a new account and PIN.
  Future<void> resetForLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kOnboardingDone);
    await _store.delete(key: _kOnboardingDone);
    await _store.delete(key: _k(_kPinHash));
    await _store.delete(key: _k(_kPinSalt));
    await _store.delete(key: _k(_kFails));
    await _store.delete(key: _k(_kLockUntil));
    await _store.delete(key: _k(_kBio));
    await _store.delete(key: _k(_kAutoLock));
  }

  // --- PIN -----------------------------------------------------------------
  Future<bool> hasPin() async =>
      (await _store.read(key: _k(_kPinHash))) != null;

  Future<void> setPin(String pin) async {
    final salt = _randomBytes(16);
    final hash = await _derive(pin, salt);
    await _store.write(key: _k(_kPinSalt), value: base64Encode(salt));
    await _store.write(key: _k(_kPinHash), value: base64Encode(hash));
    await _resetFails();
  }

  Future<PinCheck> verifyPin(String pin) async {
    final lockUntilRaw = await _store.read(key: _k(_kLockUntil));
    if (lockUntilRaw != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(int.parse(lockUntilRaw));
      final remaining = until.difference(DateTime.now());
      if (remaining > Duration.zero) {
        return PinCheck(ok: false, lockedFor: remaining);
      }
    }

    final saltRaw = await _store.read(key: _k(_kPinSalt));
    final hashRaw = await _store.read(key: _k(_kPinHash));
    if (saltRaw == null || hashRaw == null) return const PinCheck(ok: false);

    final candidate = await _derive(pin, base64Decode(saltRaw));
    if (_constantTimeEquals(candidate, base64Decode(hashRaw))) {
      await _resetFails();
      return const PinCheck(ok: true);
    }

    final fails =
        (int.tryParse(await _store.read(key: _k(_kFails)) ?? '0') ?? 0) + 1;
    await _store.write(key: _k(_kFails), value: '$fails');
    if (fails >= maxFreeAttempts) {
      // 30s, 60s, 120s ... capped at 15 minutes.
      final secs = min(900, 30 * pow(2, fails - maxFreeAttempts).toInt());
      final until = DateTime.now().add(Duration(seconds: secs));
      await _store.write(
          key: _k(_kLockUntil), value: '${until.millisecondsSinceEpoch}');
      return PinCheck(ok: false, lockedFor: Duration(seconds: secs));
    }
    return PinCheck(ok: false, attemptsLeft: maxFreeAttempts - fails);
  }

  // --- auto-lock -----------------------------------------------------------
  Future<AutoLockDelay> getAutoLockDelay() async {
    final raw = await _store.read(key: _k(_kAutoLock));
    return AutoLockDelay.values
            .where((d) => d.name == raw)
            .firstOrNull ??
        AutoLockDelay.immediate;
  }

  Future<void> setAutoLockDelay(AutoLockDelay delay) =>
      _store.write(key: _k(_kAutoLock), value: delay.name);

  static bool shouldAutoLock({
    required DateTime? pausedAt,
    required DateTime now,
    required AutoLockDelay delay,
  }) {
    if (pausedAt == null) return false;
    if (delay == AutoLockDelay.immediate) return true;
    return now.difference(pausedAt) >= delay.duration;
  }

  // --- biometrics ----------------------------------------------------------
  Future<BiometricDescriptor> describeBiometrics() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      if (!canCheck && !supported) {
        return const BiometricDescriptor(
          capability: BiometricCapability.unavailable,
          label: 'Biometrics',
          icon: Icons.fingerprint,
        );
      }

      final types = await _auth.getAvailableBiometrics();
      if (!canCheck || !supported || types.isEmpty) {
        return const BiometricDescriptor(
          capability: BiometricCapability.notEnrolled,
          label: 'Fingerprint / Face',
          icon: Icons.fingerprint,
        );
      }

      final isIOS = !kIsWeb && Platform.isIOS;
      // Reject weak-only biometrics on Android (Class 2 / weak face unlock).
      if (!isIOS &&
          types.contains(BiometricType.weak) &&
          !types.contains(BiometricType.strong) &&
          !types.contains(BiometricType.fingerprint)) {
        return const BiometricDescriptor(
          capability: BiometricCapability.weakOnly,
          label: 'Weak face unlock',
          icon: Icons.face_rounded,
        );
      }

      if (isIOS && types.contains(BiometricType.face)) {
        return const BiometricDescriptor(
          capability: BiometricCapability.available,
          label: 'Face ID',
          icon: Icons.face_rounded,
        );
      }
      if (isIOS && types.contains(BiometricType.fingerprint)) {
        return const BiometricDescriptor(
          capability: BiometricCapability.available,
          label: 'Touch ID',
          icon: Icons.fingerprint,
        );
      }
      if (types.contains(BiometricType.fingerprint) ||
          types.contains(BiometricType.strong)) {
        return const BiometricDescriptor(
          capability: BiometricCapability.available,
          label: 'Fingerprint',
          icon: Icons.fingerprint,
        );
      }
      if (types.contains(BiometricType.face)) {
        return const BiometricDescriptor(
          capability: BiometricCapability.available,
          label: 'Face unlock',
          icon: Icons.face_rounded,
        );
      }

      return const BiometricDescriptor(
        capability: BiometricCapability.available,
        label: 'Biometrics',
        icon: Icons.fingerprint,
      );
    } catch (_) {
      return const BiometricDescriptor(
        capability: BiometricCapability.unavailable,
        label: 'Biometrics',
        icon: Icons.fingerprint,
      );
    }
  }

  Future<bool> canUseBiometrics() async {
    final desc = await describeBiometrics();
    return desc.capability == BiometricCapability.available;
  }

  Future<bool> isBiometricEnabled() async =>
      (await _store.read(key: _k(_kBio))) == '1';

  Future<void> setBiometricEnabled(bool value) async {
    await _store.write(key: _k(_kBio), value: value ? '1' : '0');
    if (value) {
      await _invokeSafe<bool>('createBiometricKey');
    } else {
      await _invokeSafe<bool>('deleteBiometricKey');
    }
  }

  /// Checks whether the Keystore biometric key is still valid (not invalidated
  /// by a newly enrolled or removed fingerprint/face). If invalidated, turns
  /// biometrics off automatically and returns false.
  Future<bool> verifyBiometricKeyStillValid() async {
    if (!await isBiometricEnabled()) return false;
    if (kIsWeb || !Platform.isAndroid) return true;
    final valid = await _invokeSafe<bool>('isBiometricKeyValid') ?? true;
    if (!valid) {
      await setBiometricEnabled(false);
    }
    return valid;
  }

  Future<BiometricPromptResult> authenticateBiometric({
    String reason = 'Unlock BizApp',
  }) async {
    if (_promptInFlight) return BiometricPromptResult.cancelled;
    _promptInFlight = true;
    try {
      final stillValid = await verifyBiometricKeyStillValid();
      if (!stillValid && await isBiometricEnabled()) {
        return BiometricPromptResult.invalidated;
      }

      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
      return ok
          ? BiometricPromptResult.success
          : BiometricPromptResult.cancelled;
    } on PlatformException catch (e) {
      if (e.code == auth_error.lockedOut) {
        return BiometricPromptResult.lockedOutTemp;
      }
      if (e.code == auth_error.permanentlyLockedOut) {
        return BiometricPromptResult.lockedOutPerm;
      }
      if (e.code == auth_error.notEnrolled ||
          e.code == auth_error.notAvailable ||
          e.code == auth_error.passcodeNotSet) {
        return BiometricPromptResult.error;
      }
      return BiometricPromptResult.cancelled;
    } catch (_) {
      return BiometricPromptResult.error;
    } finally {
      _promptInFlight = false;
    }
  }

  // --- native platform helpers ---------------------------------------------
  Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await _invokeSafe<bool>('setSecureFlag', {'enabled': enabled});
  }

  Future<void> openSecuritySettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await _invokeSafe<bool>('openSecuritySettings');
  }

  @visibleForTesting
  Future<T?> invokeChannelForTest<T>(String method, [dynamic args]) =>
      _invokeSafe<T>(method, args);

  Future<T?> _invokeSafe<T>(String method, [dynamic args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } catch (_) {
      return null;
    }
  }

  // --- helpers -------------------------------------------------------------
  Future<void> _resetFails() async {
    await _store.delete(key: _k(_kFails));
    await _store.delete(key: _k(_kLockUntil));
  }

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final key =
        await _pbkdf2.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }

  List<int> _randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
