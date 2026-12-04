import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/utils/validators.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import 'auth_event.dart';
import 'auth_state.dart';

export 'auth_event.dart';
export 'auth_state.dart';

/// Drives the authentication flow: email/password and Google sign-in, guest
/// sign-in, and account creation.
///
/// Holds a single [AuthState] whose [AuthPhase] captures where the user is in
/// the flow. Delegates all I/O to the injected [AuthRepository].
///
/// Validates Requirements 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.9, 1.11.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({required AuthRepository authRepository})
    : _authRepository = authRepository,
      // Start in `restoring` so route guards and the splash wait for the
      // persisted session to load (see [AppStarted]) instead of treating the
      // user as signed out on a cold start or web deep link.
      super(const AuthState(phase: AuthPhase.restoring)) {
    on<AppStarted>(_onAppStarted);
    on<EmailSignInRequested>(_onEmailSignIn);
    on<GoogleSignInRequested>(_onGoogleSignIn);
    on<EmailSignUpSubmitted>(_onEmailSignUp);
    on<PasswordResetRequested>(_onPasswordReset);
    on<GuestRequested>(_onGuestRequested);
    on<AccountSubmitted>(_onAccountSubmitted);
    on<ProfileUpdated>(_onProfileUpdated);
    on<SignOutRequested>(_onSignOutRequested);
    on<AuthReset>(_onAuthReset);
  }

  final AuthRepository _authRepository;

  /// Restores any persisted session at startup. Firebase keeps the signed-in
  /// user across app restarts, so if one exists (and is not a guest) we load
  /// their stored profile and move straight to [AuthPhase.authenticated];
  /// otherwise the flow stays idle and the app shows Sign in.
  Future<void> _onAppStarted(AppStarted event, Emitter<AuthState> emit) async {
    final AuthUser? current = await _authRepository.restoreSession();
    if (current == null || current.isGuest || current.id == null) {
      emit(const AuthState.idle()); // no restorable real session
      return;
    }
    try {
      await _authRepository.updateLastAppOpened(current.id!);
      final AuthUser profile =
          await _authRepository.loadProfile(current.id!) ?? current;
      emit(
        state.copyWith(
          phase: AuthPhase.authenticated,
          user: profile,
          clearError: true,
        ),
      );
    } on Failure {
      // Could not reach the profile store; keep the signed-in identity so the
      // app still treats the user as authenticated rather than bouncing them
      // back to Sign in.
      emit(
        state.copyWith(
          phase: AuthPhase.authenticated,
          user: current,
          clearError: true,
        ),
      );
    }
  }

  /// Signs in with email/password after validating the inputs.
  Future<void> _onEmailSignIn(
    EmailSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (!Validators.isValidRequiredEmail(event.email)) {
      _emitError(emit, 'Enter a valid email address');
      return;
    }
    if (event.password.isEmpty) {
      _emitError(emit, 'Enter your password');
      return;
    }
    emit(state.copyWith(phase: AuthPhase.signingIn, clearError: true));
    await _completeSignIn(
      emit,
      () => _authRepository.signInWithEmail(
        email: event.email,
        password: event.password,
      ),
    );
  }

  /// Signs in with Google.
  Future<void> _onGoogleSignIn(
    GoogleSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(phase: AuthPhase.signingIn, clearError: true));
    await _completeSignIn(emit, _authRepository.signInWithGoogle);
  }

  /// Runs [signIn], then decides where the user goes: an existing profile in
  /// the backing store means they are registered (-> Home); a missing one means
  /// they must complete the Sign up form first.
  Future<void> _completeSignIn(
    Emitter<AuthState> emit,
    Future<AuthUser> Function() signIn,
  ) async {
    try {
      final AuthUser user = await signIn();
      final String? uid = user.id;
      final bool registered =
          uid != null && await _authRepository.isRegistered(uid);
      if (registered) {
        await _authRepository.updateLastLogin(uid);
        // Load the stored profile so Home/Profile have the full details.
        final AuthUser profile = await _authRepository.loadProfile(uid) ?? user;
        emit(
          state.copyWith(
            phase: AuthPhase.authenticated,
            user: profile,
            clearError: true,
          ),
        );
      } else {
        emit(
          state.copyWith(
            phase: AuthPhase.needsRegistration,
            user: user,
            clearError: true,
          ),
        );
      }
    } on Failure catch (failure) {
      _emitError(emit, failure.message ?? 'Could not sign in.');
    }
  }

  /// Creates an email/password account plus its profile.
  Future<void> _onEmailSignUp(
    EmailSignUpSubmitted event,
    Emitter<AuthState> emit,
  ) async {
    if (!Validators.isValidRequiredEmail(event.draft.email)) {
      _emitError(emit, 'Enter a valid email address');
      return;
    }
    if (!Validators.isValidPassword(event.password)) {
      _emitError(
        emit,
        'Password must be at least ${Validators.minPasswordLength} characters',
      );
      return;
    }
    emit(state.copyWith(phase: AuthPhase.creating, clearError: true));
    try {
      final AuthUser user = await _authRepository.signUpWithEmail(
        draftUser: event.draft,
        password: event.password,
      );
      emit(
        state.copyWith(
          phase: AuthPhase.authenticated,
          user: user,
          clearError: true,
        ),
      );
    } on Failure catch (failure) {
      _emitError(emit, failure.message ?? 'Could not create your account.');
    }
  }

  /// Sends a password-reset email.
  Future<void> _onPasswordReset(
    PasswordResetRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (!Validators.isValidRequiredEmail(event.email)) {
      _emitError(emit, 'Enter your email address above first');
      return;
    }
    try {
      await _authRepository.sendPasswordReset(event.email);
      emit(
        state.copyWith(phase: AuthPhase.passwordResetSent, clearError: true),
      );
    } on Failure catch (failure) {
      _emitError(emit, failure.message ?? 'Could not send the reset email.');
    }
  }

  void _emitError(Emitter<AuthState> emit, String message) {
    emit(state.copyWith(phase: AuthPhase.error, errorMessage: message));
  }

  /// Starts a guest session; the resulting user has `isGuest == true`. Any
  /// failure still lands the user in a local guest session so "Continue as
  /// guest" / "Skip" always proceeds to Home rather than silently doing
  /// nothing.
  Future<void> _onGuestRequested(
    GuestRequested event,
    Emitter<AuthState> emit,
  ) async {
    AuthUser user;
    try {
      user = await _authRepository.continueAsGuest().timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => const AuthUser.guest(),
      );
    } catch (_) {
      user = const AuthUser.guest();
    }
    emit(
      state.copyWith(
        phase: AuthPhase.authenticated,
        user: user,
        clearError: true,
      ),
    );
  }

  /// Creates an account from the submitted sign-up draft and persists it to the
  /// backing store. On success the user is authenticated (-> Home); a failure
  /// surfaces an inline error and keeps the form usable.
  Future<void> _onAccountSubmitted(
    AccountSubmitted event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(phase: AuthPhase.creating, clearError: true));
    try {
      final user = await _authRepository.createAccount(event.draft);
      emit(
        state.copyWith(
          phase: AuthPhase.authenticated,
          user: user,
          clearError: true,
        ),
      );
    } on Failure catch (failure) {
      emit(
        state.copyWith(
          phase: AuthPhase.error,
          errorMessage: failure.message ?? 'Could not create your account.',
        ),
      );
    }
  }

  /// Persists edited profile fields and refreshes [AuthState.user] on success.
  /// The mobile/uid are pinned by the repository, so only the editable fields
  /// change. A failure surfaces an inline error and keeps the user signed in.
  Future<void> _onProfileUpdated(
    ProfileUpdated event,
    Emitter<AuthState> emit,
  ) async {
    emit(state.copyWith(phase: AuthPhase.savingProfile, clearError: true));
    try {
      final AuthUser saved = await _authRepository.updateProfile(event.user);
      emit(
        state.copyWith(
          phase: AuthPhase.authenticated,
          user: saved,
          clearError: true,
        ),
      );
    } on Failure catch (failure) {
      emit(
        state.copyWith(
          phase: AuthPhase.error,
          errorMessage: failure.message ?? 'Could not save your changes.',
        ),
      );
    }
  }

  /// Signs the current user out, clears the session/user, and moves to
  /// [AuthPhase.loggedOut] so the UI can route back to Sign in.
  Future<void> _onSignOutRequested(
    SignOutRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _authRepository.signOut();
    emit(const AuthState(phase: AuthPhase.loggedOut));
  }

  /// Resets the flow back to its initial idle state.
  void _onAuthReset(AuthReset event, Emitter<AuthState> emit) {
    emit(const AuthState.idle());
  }
}
