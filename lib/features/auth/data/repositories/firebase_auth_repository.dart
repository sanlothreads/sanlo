import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../../core/error/failures.dart';
import '../../../../core/utils/date_format.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_user_model.dart';

/// Firebase-backed implementation of [AuthRepository] using email/password and
/// Google sign-in.
///
/// Google sign-in uses the Firebase provider flow directly (popup on web,
/// [FirebaseAuth.signInWithProvider] on Android/iOS), so no extra plugin is
/// needed. [FirebaseAuthException]s are translated to [AuthFailure]s carrying a
/// user-readable message.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? firebaseAuth,
    FirebaseDatabase? database,
  }) : _injectedAuth = firebaseAuth,
       _injectedDb = database;

  /// An explicitly injected instance (used in tests); when null we fall back to
  /// [FirebaseAuth.instance], resolved lazily so merely constructing this
  /// repository does not require Firebase to be initialised yet.
  final FirebaseAuth? _injectedAuth;

  /// Optional injected Realtime Database (used in tests); null falls back to
  /// [FirebaseDatabase.instance], resolved lazily for the same reason.
  final FirebaseDatabase? _injectedDb;

  FirebaseAuth get _auth => _injectedAuth ?? FirebaseAuth.instance;

  FirebaseDatabase get _db => _injectedDb ?? FirebaseDatabase.instance;

  /// Realtime Database reference for a user's profile record: `users/<uid>`.
  DatabaseReference _userRef(String uid) => _db.ref('users/$uid');

  @override
  AuthUser? get currentUser => _mapUser(_auth.currentUser);

  @override
  Future<AuthUser?> restoreSession() async {
    try {
      final User? user = await _auth
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      return _mapUser(user);
    } catch (_) {
      return currentUser;
    }
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return _requireUser(result.user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required AuthUser draftUser,
    required String password,
  }) async {
    final String email = (draftUser.email ?? '').trim();
    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      try {
        await result.user?.sendEmailVerification();
      } catch (_) {
        // Best effort: a failed verification email must not block sign-up.
      }
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
    return createAccount(draftUser.copyWith(email: email));
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    try {
      final provider = GoogleAuthProvider()..addScope('email');
      final UserCredential result = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      return _requireUser(result.user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    }
  }

  AuthUser _requireUser(User? user) {
    final mapped = _mapUser(user);
    if (mapped == null) {
      throw const AuthFailure('Sign-in failed. Please try again.');
    }
    return mapped;
  }

  String _messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'Incorrect email or password.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'email-already-in-use':
        return 'An account already exists with this email. Try signing in.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with this email using a different sign-in method.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
      case 'web-context-canceled':
      case 'canceled':
        return 'Google sign-in was cancelled.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled.';
      default:
        return e.message ?? 'Something went wrong. Please try again.';
    }
  }

  /// Finds the `admin/<key>` entry for the signed-in user: by uid, or by a
  /// Firebase-verified [email] matching the entry's `email` field.
  Future<String?> _findAdminKey(String? email, [String? uid]) async {
    if (uid != null && uid.isNotEmpty) {
      try {
        final uidSnap = await _db.ref('admin/$uid').get();
        if (uidSnap.exists) return uid;
      } catch (_) {}
    }
    final String target = (email ?? '').trim().toLowerCase();
    if (target.isEmpty) return null;
    try {
      final snapshot = await _db.ref('admin').get();
      if (!snapshot.exists || snapshot.value == null) return null;
      final Object? val = snapshot.value;
      if (val is! Map) return null;
      for (final MapEntry<dynamic, dynamic> entry in val.entries) {
        final Object? data = entry.value;
        if (data is Map) {
          final Object? stored = data['email'];
          if (stored is String && stored.trim().toLowerCase() == target) {
            return entry.key.toString();
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// The verified email of the signed-in user, used for admin matching.
  String? get _verifiedEmail => _mapUser(_auth.currentUser)?.verifiedEmail;

  @override
  Future<bool> isRegistered(String uid) async {
    try {
      final String? adminKey = await _findAdminKey(_verifiedEmail, uid);
      if (adminKey != null) return true;

      final snapshot = await _userRef(uid).get();
      if (!snapshot.exists || snapshot.value == null) return false;
      final Object? value = snapshot.value;
      if (value is! Map) return false;
      final Map map = value;
      return map.containsKey('firstName') ||
          map.containsKey('createdAt') ||
          map.containsKey('mobile');
    } on FirebaseException catch (e) {
      throw AuthFailure(e.message ?? 'Could not check your account.');
    }
  }

  @override
  Future<AuthUser?> loadProfile(String uid) async {
    try {
      final snapshot = await _userRef(uid).get();
      if (!snapshot.exists || snapshot.value == null) return null;
      final map = Map<String, dynamic>.from(snapshot.value as Map);
      final AuthUser profile = AuthUserModel.fromJson(map).toEntity();
      final AuthUser? auth = currentUser;
      return auth?.id == uid
          ? profile.copyWith(verifiedEmail: auth!.verifiedEmail)
          : profile;
    } on FirebaseException catch (e) {
      throw AuthFailure(e.message ?? 'Could not load your account.');
    }
  }

  @override
  Future<void> updateLastAppOpened(String uid) async {
    try {
      final String? adminKey = await _findAdminKey(_verifiedEmail, uid);
      final String nowStr = DateFormatX.formatTimestamp();

      if (adminKey != null) {
        // Logged-in user is an admin: update admin section under adminKey and logged-in uid
        final Map<String, dynamic> updates = <String, dynamic>{
          'lastAppOpened': nowStr,
        };
        await _db.ref('admin/$adminKey').update(updates);
        if (adminKey != uid) {
          await _db.ref('admin/$uid').update(updates);
        }
        return;
      }

      // Otherwise: check if user exists in users section, then update
      final snapshot = await _userRef(uid).get();
      if (snapshot.exists && snapshot.value is Map) {
        final Map<String, dynamic> updates = <String, dynamic>{
          'lastAppOpened': nowStr,
        };
        final Map<String, dynamic> map = Map<String, dynamic>.from(
          snapshot.value as Map,
        );
        if (map['createdAt'] == null) {
          updates['createdAt'] = nowStr;
        }
        await _userRef(uid).update(updates);
      }
    } catch (_) {}
  }

  @override
  Future<void> updateLastLogin(String uid) async {
    try {
      final String? adminKey = await _findAdminKey(_verifiedEmail, uid);
      final String nowStr = DateFormatX.formatTimestamp();

      if (adminKey != null) {
        // Logged-in user is an admin: update admin section under adminKey and logged-in uid
        final Map<String, dynamic> updates = <String, dynamic>{
          'lastOtpLogin': nowStr,
          'lastAppOpened': nowStr,
        };
        await _db.ref('admin/$adminKey').update(updates);
        if (adminKey != uid) {
          await _db.ref('admin/$uid').update(updates);
        }
        return;
      }

      // Otherwise: check if user exists in users section, then update
      final snapshot = await _userRef(uid).get();
      if (snapshot.exists && snapshot.value is Map) {
        final Map<String, dynamic> updates = <String, dynamic>{
          'lastOtpLogin': nowStr,
          'lastAppOpened': nowStr,
        };
        final Map<String, dynamic> map = Map<String, dynamic>.from(
          snapshot.value as Map,
        );
        if (map['createdAt'] == null) {
          updates['createdAt'] = nowStr;
        }
        await _userRef(uid).update(updates);
      }
    } catch (_) {}
  }

  @override
  Future<AuthUser> createAccount(AuthUser draftUser) async {
    // The user is already signed in (email or Google), so we key the profile
    // record by the authenticated uid and merge that identity with the draft.
    final current = _auth.currentUser;
    if (current == null) {
      throw const AuthFailure('You must sign in before creating an account.');
    }

    final String nowStr = DateFormatX.formatTimestamp();
    final user = draftUser.copyWith(
      id: current.uid,
      isGuest: false,
      email: current.email ?? draftUser.email,
      verifiedEmail: _mapUser(current)?.verifiedEmail,
      createdAt: nowStr,
      lastAppOpened: nowStr,
      lastOtpLogin: nowStr,
    );

    try {
      final data = AuthUserModel.fromEntity(user).toJson()
        ..['createdAt'] = nowStr
        ..['lastAppOpened'] = nowStr
        ..['lastOtpLogin'] = nowStr;
      await _userRef(current.uid).set(data);
    } on FirebaseException catch (e) {
      throw AuthFailure(e.message ?? 'Could not save your account.');
    }

    return user;
  }

  @override
  Future<AuthUser> updateProfile(AuthUser user) async {
    final current = _auth.currentUser;
    if (current == null) {
      throw const AuthFailure('You must be signed in to edit your profile.');
    }

    // Keep the uid and verified email pinned to the signed-in identity so
    // editing can never change them.
    final AuthUser toSave = user.copyWith(
      id: current.uid,
      isGuest: false,
      verifiedEmail: _mapUser(current)?.verifiedEmail,
    );

    try {
      // `update` merges the editable fields, preserving `createdAt` and any
      // other keys already stored under the user's node.
      final data = AuthUserModel.fromEntity(toSave).toJson()
        ..['updatedAt'] = ServerValue.timestamp;
      await _userRef(current.uid).update(data);
    } on FirebaseException catch (e) {
      throw AuthFailure(e.message ?? 'Could not save your changes.');
    }

    return toSave;
  }

  @override
  Future<AuthUser> continueAsGuest() async {
    // Prefer a real anonymous Firebase session, but if anonymous sign-in isn't
    // enabled / available or network is slow, fall back to a local guest instantly
    // so the user is never blocked when tapping "Skip" or "Continue as guest".
    try {
      final result = await _auth.signInAnonymously().timeout(
        const Duration(milliseconds: 500),
      );
      return AuthUser(id: result.user?.uid, isGuest: true);
    } catch (_) {
      return const AuthUser.guest();
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  /// Maps a Firebase [User] to the domain [AuthUser]; `null` stays `null`.
  AuthUser? _mapUser(User? user) {
    if (user == null) return null;
    return AuthUser(
      id: user.uid,
      isGuest: user.isAnonymous,
      email: user.email,
      verifiedEmail: user.emailVerified ? user.email : null,
    );
  }
}
