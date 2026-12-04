import 'package:equatable/equatable.dart';

import '../../domain/entities/auth_user.dart';

/// The lifecycle phase of the authentication flow.
///
/// Modelled as a single enum on [AuthState] so UI widgets can switch on the
/// current phase and transitions are trivial to assert in tests.
enum AuthPhase {
  /// Nothing in progress; the initial state.
  idle,

  /// A persisted session is being restored at startup (profile load in
  /// flight). The splash waits for this to resolve before routing.
  restoring,

  /// A sign-in request (email/password or Google) is in flight.
  signingIn,

  /// A password-reset email was sent.
  passwordResetSent,

  /// A user is signed in (including guests); [AuthState.user] is populated.
  authenticated,

  /// The user signed in (e.g. with Google) but has no profile yet: they must
  /// complete the Sign up form. [AuthState.user] carries the signed-in
  /// identity (uid + email) to seed that form.
  needsRegistration,

  /// An account-creation request is in flight.
  creating,

  /// A profile edit is being saved. [AuthState.user] still holds the signed-in
  /// user; the phase returns to [authenticated] on success.
  savingProfile,

  /// The user signed out; no [AuthState.user] and the app returns to Sign in.
  loggedOut,

  /// An error occurred; [AuthState.errorMessage] describes it.
  error,
}

/// Immutable state for the [AuthBloc].
///
/// A single object carrying the current [phase] plus the data gathered along
/// the way ([user] once authenticated, and an [errorMessage] when something
/// goes wrong).
class AuthState extends Equatable {
  const AuthState({required this.phase, this.user, this.errorMessage});

  /// The initial, idle state with no session, user, or error.
  const AuthState.idle()
    : phase = AuthPhase.idle,
      user = null,
      errorMessage = null;

  /// Current lifecycle phase.
  final AuthPhase phase;

  /// The signed-in user, present once [AuthPhase.authenticated] is reached.
  final AuthUser? user;

  /// A human-readable error message, present in [AuthPhase.error].
  final String? errorMessage;

  /// Whether a real (non-guest) user is signed in. True while a profile save is
  /// in flight too, since the user stays signed in throughout.
  bool get isAuthenticated =>
      (phase == AuthPhase.authenticated || phase == AuthPhase.savingProfile) &&
      user != null &&
      !user!.isGuest;

  /// A short display name for the signed-in user: their first name when known,
  /// otherwise "Guest". Used by the Home greeting header.
  String get displayName {
    final AuthUser? u = user;
    if (u == null || u.isGuest) return 'Guest';
    final String first = (u.firstName ?? '').trim();
    if (first.isNotEmpty) return first;
    final String last = (u.lastName ?? '').trim();
    if (last.isNotEmpty) return last;
    return 'Guest';
  }

  /// Returns a copy with the given fields replaced.
  ///
  /// Because `user` and `errorMessage` are nullable, pass the matching
  /// `clear*` flag to explicitly reset a field to `null` (a plain `null`
  /// argument is treated as "leave unchanged").
  AuthState copyWith({
    AuthPhase? phase,
    AuthUser? user,
    String? errorMessage,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return AuthState(
      phase: phase ?? this.phase,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [phase, user, errorMessage];
}
