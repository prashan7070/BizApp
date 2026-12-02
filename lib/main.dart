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
import 'core/utils/money.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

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

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      securityServiceProvider.overrideWithValue(security),
      initialLockStatusProvider.overrideWithValue(
        hasPin
            ? LockStatus.locked
            : (onboardingDone
                ? LockStatus.needsSetup
                : LockStatus.needsOnboarding),
      ),
    ],
    child: const BizApp(),
  ));
}
