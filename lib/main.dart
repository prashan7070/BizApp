import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  });

  final AppDatabase db;
  final SecurityService security;
  final LockStatus initialStatus;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  runApp(const _BizAppBootstrap());
}

Future<_BootstrapResult> _initializeApp() async {
  final security = SecurityService();
  final db = AppDatabase(await security.getOrCreateDbKey());

  // Sample data only in debug builds, never in a release build.
  if (kDebugMode) await DemoSeeder(db).seedIfEmpty();

  final biz = await db.getBusinessSettings();
  if (biz != null && biz.currencySymbol.trim().isNotEmpty) {
    Money.symbol = biz.currencySymbol.trim();
  }

  final hasPin = await security.hasPin();
  final onboardingDone = hasPin || await security.isOnboardingDone();

  return _BootstrapResult(
    db: db,
    security: security,
    initialStatus: hasPin
        ? LockStatus.locked
        : (onboardingDone
            ? LockStatus.needsSetup
            : LockStatus.needsOnboarding),
  );
}

class _BizAppBootstrap extends StatefulWidget {
  const _BizAppBootstrap();

  @override
  State<_BizAppBootstrap> createState() => _BizAppBootstrapState();
}

class _BizAppBootstrapState extends State<_BizAppBootstrap> {
  _BootstrapResult? _ready;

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
      ],
      child: const BizApp(),
    );
  }
}
