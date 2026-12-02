import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/tables.dart';
import '../providers.dart';

class AuthProfile {
  const AuthProfile({required this.name, required this.role});
  final String name;
  final UserRole role;
}

/// Exposes the current signed-in profile (Owner by default until multi-staff
/// logins are added in a later phase).
final authSessionProvider = FutureProvider<AuthProfile>((ref) async {
  final db = ref.watch(databaseProvider);
  final users = await (db.select(db.users)..limit(1)).get();
  if (users.isEmpty) {
    return const AuthProfile(name: 'Owner', role: UserRole.owner);
  }
  final u = users.first;
  return AuthProfile(name: u.name, role: u.role);
});
