import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database/app_database.dart';
import 'security/security_service.dart';

/// Both are created in main() and injected through ProviderScope overrides.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider not overridden'),
);

final securityServiceProvider = Provider<SecurityService>(
  (ref) => throw UnimplementedError('securityServiceProvider not overridden'),
);

/// Switches the active account session (DB + SecurityService) to [accountId].
final switchAccountProvider =
    Provider<Future<void> Function(String accountId)>(
  (ref) => (_) async {},
);

/// Optional solid fallback for the bottom navigation bar on slower phones.
final simpleNavBarProvider = StateProvider<bool>((ref) => false);
