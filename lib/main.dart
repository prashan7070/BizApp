import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'core/database/demo_seeder.dart';
import 'core/providers.dart';
import 'core/security/lock_controller.dart';
import 'core/security/security_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/money.dart';
import 'features/auth/splash_screen.dart';

class _BootstrapResult {
  const _BootstrapResult({
    required this.db,
    required this.security,
    required this.initialStatus,
    required this.darkMode,
  });

  final AppDatabase db;
  final SecurityService security;
  final LockStatus initialStatus;
  final bool darkMode;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(const _BizAppBootstrap());
}

Future<AppDatabase> _openAccountDb(
  SecurityService security, {
  bool seedIfDebug = false,
}) async {
  final db = AppDatabase(
    await security.getOrCreateDbKey(),
    fileName: AppDatabase.fileNameForAccount(security.accountId),
  );
  // Sample data only in debug builds, never in a release build.
  if (kDebugMode && seedIfDebug) {
    await DemoSeeder(db).seedIfEmpty();
  }
  final biz = await db.getBusinessSettings();
  Money.symbol = (biz != null && biz.currencySymbol.trim().isNotEmpty)
      ? biz.currencySymbol.trim()
      : 'Rs';
  return db;
}

Future<_BootstrapResult> _initializeApp() async {
  final prefs = await SharedPreferences.getInstance();
  final darkMode = prefs.getBool('dark_mode_v1') ?? false;
  final accountId = await SecurityService.getActiveAccountId();
  final loggedOut = await SecurityService.isLoggedOut();
  final security = SecurityService(accountId: accountId);
  final db = await _openAccountDb(security, seedIfDebug: !loggedOut);

  final onboardingDone = await security.isOnboardingDone();
  if (loggedOut) {
    return _BootstrapResult(
      db: db,
      security: security,
      initialStatus: onboardingDone
          ? LockStatus.needsSetup
          : LockStatus.needsOnboarding,
      darkMode: darkMode,
    );
  }

  final hasPin = await security.hasPin();
  final done = hasPin || onboardingDone;

  return _BootstrapResult(
    db: db,
    security: security,
    initialStatus: hasPin
        ? LockStatus.locked
        : (done ? LockStatus.needsSetup : LockStatus.needsOnboarding),
    darkMode: darkMode,
  );
}

class _BizAppBootstrap extends StatefulWidget {
  const _BizAppBootstrap();

  @override
  State<_BizAppBootstrap> createState() => _BizAppBootstrapState();
}

class _BizAppBootstrapState extends State<_BizAppBootstrap> {
  _BootstrapResult? _ready;

  Future<void> _switchAccount(String accountId) async {
    final current = _ready;
    if (current == null) return;
    final newSec = current.security.scoped(accountId);
    await SecurityService.setActiveAccount(accountId);
    final newDb = await _openAccountDb(newSec);
    await current.db.close();
    if (!mounted) {
      await newDb.close();
      return;
    }
    setState(() {
      _ready = _BootstrapResult(
        db: newDb,
        security: newSec,
        initialStatus: current.initialStatus,
        darkMode: current.darkMode,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _ready;
    if (ready == null) {
      return MaterialApp(
        title: 'BizApp',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: SplashScreen<_BootstrapResult>(
          onInit: _initializeApp,
          onReady: (res) => setState(() => _ready = res),
        ),
      );
    }

    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(ready.db),
        securityServiceProvider.overrideWithValue(ready.security),
        initialLockStatusProvider.overrideWithValue(ready.initialStatus),
        switchAccountProvider.overrideWithValue(_switchAccount),
        themeModeProvider.overrideWith(
          (ref) => ready.darkMode ? ThemeMode.dark : ThemeMode.light,
        ),
      ],
      child: const BizApp(),
    );
  }
}
