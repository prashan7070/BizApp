import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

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

/// Everything security related lives here:
///  * the 256-bit database key (random, stored in Keystore / Keychain)
///  * the app PIN (never stored; only a salted PBKDF2 hash)
///  * brute-force lockout with growing delays
///  * optional biometric unlock
class SecurityService {
  SecurityService({FlutterSecureStorage? storage, LocalAuthentication? auth})
      : _store = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
        _auth = auth ?? LocalAuthentication();

  final FlutterSecureStorage _store;
  final LocalAuthentication _auth;

  static const _kDbKey = 'db_key_v1';
  static const _kPinHash = 'pin_hash_v1';
  static const _kPinSalt = 'pin_salt_v1';
  static const _kFails = 'pin_fails_v1';
  static const _kLockUntil = 'pin_lock_until_v1';
  static const _kBio = 'bio_enabled_v1';
  static const _kOnboardingDone = 'onboarding_done_v1';

  static const maxFreeAttempts = 5;

  final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 150000,
    bits: 256,
  );

  // --- database key --------------------------------------------------------
  Future<String> getOrCreateDbKey() async {
    var key = await _store.read(key: _kDbKey);
    if (key == null) {
      key = _randomBytes(32).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      await _store.write(key: _kDbKey, value: key);
    }
    return key;
  }

  // --- onboarding ----------------------------------------------------------
  Future<bool> isOnboardingDone() async =>
      (await _store.read(key: _kOnboardingDone)) == '1';

  Future<void> setOnboardingDone() =>
      _store.write(key: _kOnboardingDone, value: '1');

  // --- PIN -----------------------------------------------------------------
  Future<bool> hasPin() async => (await _store.read(key: _kPinHash)) != null;

  Future<void> setPin(String pin) async {
    final salt = _randomBytes(16);
    final hash = await _derive(pin, salt);
    await _store.write(key: _kPinSalt, value: base64Encode(salt));
    await _store.write(key: _kPinHash, value: base64Encode(hash));
    await _resetFails();
  }

  Future<PinCheck> verifyPin(String pin) async {
    final lockUntilRaw = await _store.read(key: _kLockUntil);
    if (lockUntilRaw != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(int.parse(lockUntilRaw));
      final remaining = until.difference(DateTime.now());
      if (remaining > Duration.zero) {
        return PinCheck(ok: false, lockedFor: remaining);
      }
    }

    final saltRaw = await _store.read(key: _kPinSalt);
    final hashRaw = await _store.read(key: _kPinHash);
    if (saltRaw == null || hashRaw == null) return const PinCheck(ok: false);

    final candidate = await _derive(pin, base64Decode(saltRaw));
    if (_constantTimeEquals(candidate, base64Decode(hashRaw))) {
      await _resetFails();
      return const PinCheck(ok: true);
    }

    final fails = (int.tryParse(await _store.read(key: _kFails) ?? '0') ?? 0) + 1;
    await _store.write(key: _kFails, value: '$fails');
    if (fails >= maxFreeAttempts) {
      // 30s, 60s, 120s ... capped at 15 minutes.
      final secs = min(900, 30 * pow(2, fails - maxFreeAttempts).toInt());
      final until = DateTime.now().add(Duration(seconds: secs));
      await _store.write(
          key: _kLockUntil, value: '${until.millisecondsSinceEpoch}');
      return PinCheck(ok: false, lockedFor: Duration(seconds: secs));
    }
    return PinCheck(ok: false, attemptsLeft: maxFreeAttempts - fails);
  }

  // --- biometrics ----------------------------------------------------------
  Future<bool> canUseBiometrics() async {
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> isBiometricEnabled() async =>
      (await _store.read(key: _kBio)) == '1';

  Future<void> setBiometricEnabled(bool value) =>
      _store.write(key: _kBio, value: value ? '1' : '0');

  Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock BizApp',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  // --- helpers -------------------------------------------------------------
  Future<void> _resetFails() async {
    await _store.delete(key: _kFails);
    await _store.delete(key: _kLockUntil);
  }

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final key = await _pbkdf2.deriveKeyFromPassword(password: pin, nonce: salt);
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
