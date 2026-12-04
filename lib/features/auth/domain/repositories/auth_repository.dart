import '../entities/auth_user.dart';

/// Contract for authentication: email/password and Google sign-in, account
/// creation, and guest sessions. Implementations throw an [AuthFailure] with a
/// user-readable message when a request fails.
abstract interface class AuthRepository {
  /// Signs in an existing account with [email] and [password].
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Creates a Firebase account for [draftUser]'s email with [password], saves
  /// the profile, and returns the signed-in user.
  Future<AuthUser> signUpWithEmail({
    required AuthUser draftUser,
    required String password,
  });

  /// Signs in (or up) with a Google account. The returned user may not have a
  /// profile yet; check [isRegistered].
  Future<AuthUser> signInWithGoogle();

  /// Sends a password-reset email to [email].
  Future<void> sendPasswordReset(String email);

  /// Whether a profile record already exists in the backing store for the
  /// user identified by [uid]. Used after sign-in to decide whether to send
  /// the user to Home (existing account) or to the Sign up form (new account
  /// that must be registered first).
  Future<bool> isRegistered(String uid);

  /// Loads the stored profile for [uid], or `null` when no record exists.
  Future<AuthUser?> loadProfile(String uid);

  /// Persists the profile for an already signed-in user (e.g. a first-time
  /// Google user completing the sign-up form). The record is keyed by the
  /// authenticated uid.
  Future<AuthUser> createAccount(AuthUser draftUser);

  /// Persists edited profile fields (first/last name, email, gender, address)
  /// for the signed-in [user] to the backing store. The uid is never changed.
  /// Returns the saved user.
  Future<AuthUser> updateProfile(AuthUser user);

  /// Starts a guest session (no credentials).
  Future<AuthUser> continueAsGuest();

  /// Updates the `lastAppOpened` timestamp for an active user.
  Future<void> updateLastAppOpened(String uid);

  /// Updates the login timestamp (stored as `lastOtpLogin`) for a user who
  /// just signed in.
  Future<void> updateLastLogin(String uid);

  /// Signs the current user out, ending their session.
  Future<void> signOut();

  /// Waits for the persisted session to load (on web, Firebase restores it
  /// asynchronously, so [currentUser] is `null` for a moment after startup) and
  /// returns the signed-in user, or `null` if there is none.
  Future<AuthUser?> restoreSession();

  /// Currently signed-in user, or `null` if none.
  AuthUser? get currentUser;
}
