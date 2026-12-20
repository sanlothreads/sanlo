import 'package:flutter_test/flutter_test.dart';
import 'package:sanlo/features/admin/data/repositories/mock_admin_access_repository.dart';
import 'package:sanlo/features/admin/domain/repositories/admin_access_repository.dart';

void main() {
  group('normalizeMobile', () {
    test('keeps last 10 digits, ignoring prefix and spacing', () {
      expect(normalizeMobile('+91 76657 73775'), '7665773775');
      expect(normalizeMobile('917665773775'), '7665773775');
      expect(normalizeMobile('7665773775'), '7665773775');
      expect(normalizeMobile(null), '');
      expect(normalizeMobile(''), '');
    });
  });

  group('MockAdminAccessRepository', () {
    final repo = MockAdminAccessRepository(
      admins: <String, String>{
        'A1DE81s9S0bUwDahQNOBxywdyXi1': 'SANLO THREADS',
        'Owner@Example.com': 'HIMANSHU KUMAWAT',
      },
    );

    test('matches an entry keyed by the uid, with no verified email', () async {
      final a = await repo.lookupAdmin(uid: 'A1DE81s9S0bUwDahQNOBxywdyXi1');
      expect(a?.name, 'SANLO THREADS');
    });

    test('matches a verified email case-insensitively', () async {
      final a = await repo.lookupAdmin(
        uid: 'some-other-uid',
        verifiedEmail: ' owner@example.COM ',
      );
      expect(a?.name, 'HIMANSHU KUMAWAT');
    });

    test('rejects unknown, empty, and missing identities', () async {
      expect(
        await repo.isAdmin(uid: 'unknown', verifiedEmail: 'x@example.com'),
        isFalse,
      );
      expect(await repo.isAdmin(uid: '', verifiedEmail: ''), isFalse);
      expect(await repo.isAdmin(), isFalse);
    });
  });
}
