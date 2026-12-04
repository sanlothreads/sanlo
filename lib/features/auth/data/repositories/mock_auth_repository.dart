import '../../../../core/error/failures.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';

/// In-memory mock implementation of [AuthRepository].
///
/// Keeps accounts (email -> password) in memory; Google sign-in signs in a
/// fixed demo user. Intended for local development and testing before a real
/// backend is wired in.
class MockAuthRepository implements AuthRepository {
  /// Registered email/password accounts, keyed by lower-cased email.
  final Map<String, String> _passwords = {};

  /// Ids of registered accounts, keyed by lower-cased email.
  final Map<String, String> _ids = {};

  /// In-memory store of registered profiles, keyed by user id.
  final Map<String, AuthUser> _profiles = {};

  AuthUser? _currentUser;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Future<AuthUser?> restoreSession() async => _currentUser;

  String _key(String email) => email.trim().toLowerCase();

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final String key = _key(email);
    if (_passwords[key] != password) {
      throw const AuthFailure('Incorrect email or password.');
    }
    final AuthUser user = AuthUser(id: _ids[key], email: key);
    _currentUser = user;
    return user;
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required AuthUser draftUser,
    required String password,
  }) async {
    final String key = _key(draftUser.email ?? '');
    if (_passwords.containsKey(key)) {
      throw const AuthFailure(
        'An account already exists with this email. Try signing in.',
      );
    }
    final String id = 'mock-user-${DateTime.now().microsecondsSinceEpoch}';
    _passwords[key] = password;
    _ids[key] = id;
    _currentUser = AuthUser(id: id, email: key);
    return createAccount(draftUser.copyWith(email: key));
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    const String email = 'google.user@example.com';
    final String id = _ids.putIfAbsent(email, () => 'mock-google-user');
    final AuthUser user = AuthUser(id: id, email: email, verifiedEmail: email);
    _currentUser = user;
    return user;
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<bool> isRegistered(String uid) async => _profiles.containsKey(uid);

  @override
  Future<AuthUser?> loadProfile(String uid) async => _profiles[uid];

  @override
  Future<AuthUser> createAccount(AuthUser draftUser) async {
    // Prefer the signed-in user's id so the profile is keyed the same way
    // [isRegistered] later looks it up.
    final String id =
        _currentUser?.id ??
        draftUser.id ??
        'mock-user-${DateTime.now().microsecondsSinceEpoch}';
    final AuthUser user = draftUser.copyWith(
      id: id,
      isGuest: false,
      verifiedEmail: _currentUser?.verifiedEmail,
    );
    _profiles[id] = user;
    _currentUser = user;
    return user;
  }

  @override
  Future<AuthUser> updateProfile(AuthUser user) async {
    final AuthUser toSave = user.copyWith(
      id: _currentUser?.id ?? user.id,
      isGuest: false,
      verifiedEmail: _currentUser?.verifiedEmail,
    );
    final String? id = toSave.id;
    if (id != null) _profiles[id] = toSave;
    _currentUser = toSave;
    return toSave;
  }

  @override
  Future<AuthUser> continueAsGuest() async {
    const user = AuthUser.guest();
    _currentUser = user;
    return user;
  }

  @override
  Future<void> updateLastAppOpened(String uid) async {}

  @override
  Future<void> updateLastLogin(String uid) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
  }
}
