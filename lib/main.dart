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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final security = SecurityService();
  final db = AppDatabase(await security.getOrCreateDbKey());

  // Sample data only in debug builds, never in a release build.
  if (kDebugMode) await DemoSeeder(db).seedIfEmpty();

  final hasPin = await security.hasPin();

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      securityServiceProvider.overrideWithValue(security),
      initialLockStatusProvider.overrideWithValue(
          hasPin ? LockStatus.locked : LockStatus.needsSetup),
    ],
    child: const BizApp(),
  ));
}
