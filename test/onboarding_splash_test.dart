import 'dart:async';

import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/providers.dart';
import 'package:drift/native.dart';
import 'package:bizapp/core/security/lock_controller.dart';
import 'package:bizapp/core/security/security_service.dart';
import 'package:bizapp/features/auth/onboarding_screen.dart';
import 'package:bizapp/features/auth/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemStore extends FlutterSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    data.remove(key);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('First launch shows onboarding, Skip reaches PIN setup',
      (tester) async {
    final store = _MemStore();
    final sec = SecurityService(storage: store);
    expect(await sec.isOnboardingDone(), isFalse);

    final container = ProviderContainer(
      overrides: [
        securityServiceProvider.overrideWithValue(sec),
        initialLockStatusProvider.overrideWithValue(LockStatus.needsOnboarding),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: OnboardingScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(container.read(lockProvider), LockStatus.needsOnboarding);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(await sec.isOnboardingDone(), isTrue);
    expect(container.read(lockProvider), LockStatus.needsSetup);
    // Flag is stored in SharedPreferences, not in secure keystore.
    expect(store.data.containsKey('onboarding_done_v1'), isFalse);

    // Relaunch with no PIN goes straight to PIN setup, not onboarding.
    final hasPin = await sec.hasPin();
    final onboardingDone = hasPin || await sec.isOnboardingDone();
    final nextInitial = hasPin
        ? LockStatus.locked
        : (onboardingDone ? LockStatus.needsSetup : LockStatus.needsOnboarding);
    expect(nextInitial, LockStatus.needsSetup);
  });

  testWidgets('Splash waits for both init and minimum 900ms, supports retry',
      (tester) async {
    final initCompleter = Completer<String>();
    String? readyValue;

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen<String>(
          onInit: () => initCompleter.future,
          onReady: (v) => readyValue = v,
        ),
      ),
    );

    // Complete init at 300ms — splash must still wait until 900ms.
    await tester.pump(const Duration(milliseconds: 300));
    initCompleter.complete('ok');
    await tester.pump(const Duration(milliseconds: 400));
    expect(readyValue, isNull);

    // Past 900ms + 250ms exit animation -> ready fires.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 300));
    expect(readyValue, 'ok');
  });

  testWidgets('Splash shows friendly Try again on init error', (tester) async {
    var attempts = 0;
    String? readyValue;

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen<String>(
          onInit: () async {
            attempts++;
            if (attempts == 1) throw StateError('db_secret_failure');
            return 'recovered';
          },
          onReady: (v) => readyValue = v,
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Try again'), findsOneWidget);
    // Raw exception must never appear on screen.
    expect(find.textContaining('db_secret_failure'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 300));
    expect(readyValue, 'recovered');
  });

  testWidgets(
      'No overflow on 320x640 at 130% text scale and reduced motion works',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: OnboardingScreen(onFinished: () {}),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Get started'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Logout clears PIN, onboarding flag, and DB data back to onboarding',
      () async {
    final store = _MemStore();
    final sec = SecurityService(storage: store);
    await sec.setOnboardingDone();
    await sec.setPin('1234');
    expect(await sec.hasPin(), isTrue);
    expect(await sec.isOnboardingDone(), isTrue);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.addCustomer(name: 'Test Customer');
    expect(await db.select(db.customers).get(), hasLength(1));

    final container = ProviderContainer(
      overrides: [
        initialLockStatusProvider.overrideWithValue(LockStatus.unlocked),
      ],
    );
    addTearDown(container.dispose);

    await sec.resetForLogout();
    await db.resetAllData();
    container.read(lockProvider.notifier).logout();

    expect(await sec.hasPin(), isFalse);
    expect(await sec.isOnboardingDone(), isFalse);
    expect(await db.select(db.customers).get(), isEmpty);
    expect(container.read(lockProvider), LockStatus.needsOnboarding);
  });

  test('logoutSession preserves old PIN and allows creating a new account PIN',
      () async {
    final store = _MemStore();
    final sec = SecurityService(storage: store);
    await sec.setOnboardingDone();
    await sec.setPin('112233');
    await SecurityService.setActiveAccount('default', label: 'Shop A');

    await sec.logoutSession(label: 'Shop A');
    expect(await SecurityService.isLoggedOut(), isTrue);
    expect(await sec.isOnboardingDone(), isFalse);

    final accounts = await SecurityService.listSavedAccounts();
    expect(accounts.map((a) => a.id), contains('default'));

    // New account gets a separate PIN without overwriting Shop A's PIN.
    final newSec = sec.scoped('acc_2');
    await newSec.setPin('445566');
    expect((await newSec.verifyPin('445566')).ok, isTrue);
    expect((await sec.scoped('default').verifyPin('112233')).ok, isTrue);
  });
}
