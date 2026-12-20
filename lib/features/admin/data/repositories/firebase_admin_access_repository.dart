import 'package:firebase_database/firebase_database.dart';

import '../../domain/repositories/admin_access_repository.dart';

/// Reads the Realtime Database `admin` node to decide whether the signed-in
/// user is an admin, returning the matching record's name.
///
/// A user matches an entry keyed by their uid, or an entry whose `email`
/// equals their verified email (compared case-insensitively):
/// ```
/// admin/
///   <uid>/  { email: "owner@example.com", name: "SANLO THREADS", mobile: "+91..." }
///   Admin2/ { email: "other@example.com", name: "HIMANSHU KUMAWAT" }
/// ```
class FirebaseAdminAccessRepository implements AdminAccessRepository {
  FirebaseAdminAccessRepository({FirebaseDatabase? database})
    : _injectedDb = database;

  final FirebaseDatabase? _injectedDb;
  FirebaseDatabase get _db => _injectedDb ?? FirebaseDatabase.instance;

  @override
  Future<bool> isAdmin({String? uid, String? verifiedEmail}) async =>
      (await lookupAdmin(uid: uid, verifiedEmail: verifiedEmail)) != null;

  @override
  Future<AdminAccount?> lookupAdmin({
    String? uid,
    String? verifiedEmail,
  }) async {
    try {
      final String id = (uid ?? '').trim();
      if (id.isNotEmpty) {
        final DataSnapshot byUid = await _db.ref('admin/$id').get();
        if (byUid.exists) return _toAccount(byUid.value);
      }
      final String email = normalizeEmail(verifiedEmail);
      if (email.isEmpty) return null;
      final DataSnapshot snapshot = await _db.ref('admin').get();
      final Object? value = snapshot.value;
      if (!snapshot.exists || value is! Map) return null;
      for (final Object? entry in value.values) {
        if (entry is Map) {
          final Object? stored = entry['email'];
          if (stored is String && normalizeEmail(stored) == email) {
            return _toAccount(entry);
          }
        }
      }
      return null;
    } catch (_) {
      // On any read error, fail closed (treat as non-admin) so a transient
      // issue never grants admin access.
      return null;
    }
  }

  AdminAccount _toAccount(Object? data) {
    final Object? name = data is Map ? data['name'] : null;
    final Object? mobile = data is Map ? data['mobile'] : null;
    return AdminAccount(
      name: name is String ? name : 'Admin',
      mobile: mobile is String ? mobile : '',
    );
  }
}
