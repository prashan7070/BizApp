import 'package:flutter_riverpod/flutter_riverpod.dart';

enum LockStatus {
  needsOnboarding,
  needsSetup,
  locked,
  unlocking,
  unlocked,
  lockedOut,
}

/// Set in main() once we know whether onboarding and a PIN already exist.
final initialLockStatusProvider =
    Provider<LockStatus>((ref) => LockStatus.locked);

class LockController extends Notifier<LockStatus> {
  @override
  LockStatus build() => ref.watch(initialLockStatusProvider);

  void finishOnboarding() => state = LockStatus.needsSetup;

  void beginUnlocking() {
    if (state == LockStatus.locked) {
      state = LockStatus.unlocking;
    }
  }

  void cancelUnlocking() {
    if (state == LockStatus.unlocking) {
      state = LockStatus.locked;
    }
  }

  void markLockedOut() {
    if (state != LockStatus.unlocked) {
      state = LockStatus.lockedOut;
    }
  }

  void unlock() => state = LockStatus.unlocked;

  void lock() {
    if (state == LockStatus.unlocked) state = LockStatus.locked;
  }

  void logout() => state = LockStatus.needsOnboarding;
}

final lockProvider =
    NotifierProvider<LockController, LockStatus>(LockController.new);
