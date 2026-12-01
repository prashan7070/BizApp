import 'package:flutter_riverpod/flutter_riverpod.dart';

enum LockStatus { needsSetup, locked, unlocked }

/// Set in main() once we know whether a PIN already exists.
final initialLockStatusProvider =
    Provider<LockStatus>((ref) => LockStatus.locked);

class LockController extends Notifier<LockStatus> {
  @override
  LockStatus build() => ref.watch(initialLockStatusProvider);

  void unlock() => state = LockStatus.unlocked;

  void lock() {
    if (state == LockStatus.unlocked) state = LockStatus.locked;
  }
}

final lockProvider =
    NotifierProvider<LockController, LockStatus>(LockController.new);
