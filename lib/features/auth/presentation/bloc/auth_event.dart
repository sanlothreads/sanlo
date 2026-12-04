import 'package:equatable/equatable.dart';

import '../../domain/entities/auth_user.dart';

/// Events accepted by the [AuthBloc].
///
/// Sealed so the bloc's `on<Event>` handlers exhaustively cover every case and
/// the compiler flags any new event that lacks a handler.
sealed class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => const [];
}

/// Signs in with an existing email/password account.
final class EmailSignInRequested extends AuthEvent {
  const EmailSignInRequested({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];
}

/// Signs in (or up) with a Google account.
final class GoogleSignInRequested extends AuthEvent {
  const GoogleSignInRequested();
}

/// Creates an email/password account from the sign-up form. [draft] carries the
/// profile fields and the email; [password] is used only to create the login.
final class EmailSignUpSubmitted extends AuthEvent {
  const EmailSignUpSubmitted({required this.draft, required this.password});

  final AuthUser draft;
  final String password;

  @override
  List<Object?> get props => [draft, password];
}

/// Sends a password-reset email to [email].
final class PasswordResetRequested extends AuthEvent {
  const PasswordResetRequested(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

/// Requests a guest session (no credentials).
final class GuestRequested extends AuthEvent {
  const GuestRequested();
}

/// Dispatched once at startup to restore any persisted session. If a user is
/// already signed in (Firebase keeps the session across restarts), the bloc
/// loads their stored profile and moves to [AuthPhase.authenticated].
final class AppStarted extends AuthEvent {
  const AppStarted();
}

/// Signs the current user out and returns the flow to a signed-out state.
final class SignOutRequested extends AuthEvent {
  const SignOutRequested();
}

/// Submits edited profile fields for the signed-in user to be persisted. The
/// [user] carries the updated first/last name, email, gender, and address; the
/// mobile and uid are preserved by the repository.
final class ProfileUpdated extends AuthEvent {
  const ProfileUpdated(this.user);

  /// The edited user to persist.
  final AuthUser user;

  @override
  List<Object?> get props => [user];
}

/// Submits a sign-up draft for an already signed-in user (e.g. first-time
/// Google sign-in) to create their profile.
final class AccountSubmitted extends AuthEvent {
  const AccountSubmitted(this.draft);

  /// The draft user assembled from the sign-up form.
  final AuthUser draft;

  @override
  List<Object?> get props => [draft];
}

/// Resets the bloc back to its initial idle state.
final class AuthReset extends AuthEvent {
  const AuthReset();
}
