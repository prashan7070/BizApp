import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/common.dart';

final _auditProvider = StreamProvider<List<AuditLog>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.auditLogs)
        ..orderBy([(t) => OrderingTerm.desc(t.at)])
        ..limit(200))
      .watch();
});

class AuditScreen extends ConsumerWidget {
  const AuditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(_auditProvider);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Activity log'),
            Expanded(
              child: logs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const EmptyState(
                    title: 'Couldn\'t load the log',
                    message: 'Please close and reopen the app.'),
                data: (list) => list.isEmpty
                    ? const EmptyState(
                        title: 'Nothing recorded yet',
                        message:
                            'Sales, stock changes and new records are logged here.')
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final l = list[i];
                          return TileCard(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(_friendlyAction(l.action),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      if (l.detail != null)
                                        Text(l.detail!,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted)),
                                    ],
                                  ),
                                ),
                                Text(DateFormat('MMM d, h:mm a').format(l.at),
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.muted)),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _friendlyAction(String action) => switch (action) {
      'auth.unlock.biometric' => 'Unlocked with biometrics',
      'auth.unlock.pin' => 'Unlocked with PIN',
      'auth.fail' => 'Failed PIN attempt',
      'auth.lockout' => 'Locked out after failed PINs',
      'auth.biometric.enabled' => 'Biometric unlock enabled',
      'auth.biometric.disabled' => 'Biometric unlock disabled',
      'auth.pin.changed' => 'PIN changed',
      _ => action,
    };
