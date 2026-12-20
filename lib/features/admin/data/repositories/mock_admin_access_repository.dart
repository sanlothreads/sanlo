import '../../domain/repositories/admin_access_repository.dart';

/// In-memory [AdminAccessRepository] used in tests and when running without a
/// live database.
class MockAdminAccessRepository implements AdminAccessRepository {
  MockAdminAccessRepository({Map<String, String>? admins})
    : _admins =
          admins ??
          const <String, String>{
            'admin@sanlo.test': 'SANLO THREADS',
            'admin2@sanlo.test': 'HIMANSHU KUMAWAT',
          };

  /// Map of admin uid or email (keys containing `@`) to display name.
  final Map<String, String> _admins;

  @override
  Future<bool> isAdmin({String? uid, String? verifiedEmail}) async =>
      (await lookupAdmin(uid: uid, verifiedEmail: verifiedEmail)) != null;

  @override
  Future<AdminAccount?> lookupAdmin({
    String? uid,
    String? verifiedEmail,
  }) async {
    final String id = (uid ?? '').trim();
    if (id.isNotEmpty && _admins.containsKey(id)) {
      return AdminAccount(name: _admins[id]!, mobile: '');
    }
    final String email = normalizeEmail(verifiedEmail);
    if (email.isEmpty) return null;
    for (final MapEntry<String, String> e in _admins.entries) {
      if (e.key.contains('@') && normalizeEmail(e.key) == email) {
        return AdminAccount(name: e.value, mobile: '');
      }
    }
    return null;
  }
}
