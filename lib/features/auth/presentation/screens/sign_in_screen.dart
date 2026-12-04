import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/image_placeholder.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../admin/domain/repositories/admin_access_repository.dart';
import '../../domain/entities/auth_user.dart';
import '../bloc/auth_bloc.dart';

/// The Sign in / Welcome screen.
///
/// Presents the brand header with a "Skip" (continue-as-guest) action, a hero
/// placeholder, the headline/subtext, email + password fields with a "Forgot
/// password?" link, a "Continue with Google" button, a "Continue as guest"
/// secondary action, and a "Create an account" link to the Sign up screen.
///
/// The screen is purely presentational around the app-wide [AuthBloc]: it reads
/// the bloc via `context.read` and reacts to [AuthState] through a
/// [BlocConsumer]. It does not create a [BlocProvider] — `app.dart` provides the
/// bloc. On [AuthPhase.authenticated] it navigates to Home (or the Admin
/// Dashboard for admins); on [AuthPhase.needsRegistration] it opens Sign up.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;

  /// Guards against running the post-auth navigation more than once.
  bool _routing = false;

  @override
  void initState() {
    super.initState();
    // Clear any stale auth state (e.g. a previous error) when the screen opens.
    context.read<AuthBloc>().add(const AuthReset());
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _signIn() {
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
      EmailSignInRequested(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      ),
    );
  }

  void _signInWithGoogle() {
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(const GoogleSignInRequested());
  }

  void _forgotPassword() {
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(
      PasswordResetRequested(_emailController.text.trim()),
    );
  }

  void _continueAsGuest() {
    context.read<AuthBloc>().add(const GuestRequested());
  }

  /// After sign-in, check the admin allow-list (Firebase `admin` node) *first*:
  /// an admin lands on the Admin Dashboard regardless of whether they have a
  /// customer profile. Otherwise fall back to the normal flow — Home for a
  /// registered user, or Sign up when the account has no profile yet.
  ///
  /// Guests, and users without a verified email, skip the admin lookup.
  Future<void> _handleAuthed(AuthState state) async {
    if (_routing) return;
    _routing = true;
    final AuthUser? user = state.user;
    final String? adminKey = user?.adminKey;
    if (user == null || user.isGuest) {
      if (!mounted) return;
      context.goNamed(Routes.homeName);
      return;
    }
    if (adminKey != null) {
      final AdminAccessRepository adminAccess = context
          .read<AdminAccessRepository>();
      final bool isAdmin = await adminAccess.isAdmin(adminKey);
      if (!mounted) return;
      if (isAdmin) {
        context.goNamed(Routes.adminDashboardName);
        return;
      }
    }
    if (!mounted) return;
    if (state.phase == AuthPhase.needsRegistration) {
      _routing = false; // allow retry if they come back
      context.pushNamed(Routes.signUpName, extra: state.user);
      return;
    }
    context.goNamed(Routes.homeName);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: ResponsiveCenter(
          child: BlocConsumer<AuthBloc, AuthState>(
            listener: (BuildContext context, AuthState state) {
              if (state.phase == AuthPhase.authenticated ||
                  state.phase == AuthPhase.needsRegistration) {
                _handleAuthed(state);
              } else if (state.phase == AuthPhase.passwordResetSent) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Password reset email sent. Check your inbox.',
                    ),
                  ),
                );
              }
            },
            builder: (BuildContext context, AuthState state) {
              final bool isBusy =
                  state.phase == AuthPhase.signingIn ||
                  state.phase == AuthPhase.creating;
              final bool hasError = state.phase == AuthPhase.error;

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _buildHeader(context, textTheme),
                    const SizedBox(height: AppSpacing.lg),
                    const ImagePlaceholder(
                      height: 200,
                      icon: Icons.checkroom,
                      caption: '[Hero photo – your shop / work]',
                      backgroundColor: AppColors.primaryLight,
                      foregroundColor: AppColors.primary,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Clothes stitched to your exact measure',
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Sign in to track your orders, or continue as a guest.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _buildLabel(textTheme, 'Email'),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _emailController,
                      enabled: !isBusy,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const <String>[AutofillHints.email],
                      decoration: const InputDecoration(hintText: 'Email'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildLabel(textTheme, 'Password'),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _passwordController,
                      enabled: !isBusy,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const <String>[AutofillHints.password],
                      onSubmitted: isBusy ? null : (_) => _signIn(),
                      decoration: InputDecoration(
                        hintText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: isBusy ? null : _forgotPassword,
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    if (hasError && state.errorMessage != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        state.errorMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    PrimaryButton(
                      label: 'Sign in',
                      loading: isBusy,
                      onPressed: _signIn,
                    ),
                    const SizedBox(height: AppSpacing.smd),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isBusy ? null : _signInWithGoogle,
                        icon: const Icon(Icons.g_mobiledata, size: 28),
                        label: const Text('Continue with Google'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.smd),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: isBusy ? null : _continueAsGuest,
                        child: const Text('Continue as guest'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _buildSignUpLink(context, textTheme),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, TextTheme textTheme) {
    return Row(
      children: <Widget>[
        const Icon(Icons.content_cut, color: AppColors.primary, size: 28),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Sanlo',
          style: textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        TextButton(onPressed: _continueAsGuest, child: const Text('Skip')),
      ],
    );
  }

  Widget _buildLabel(TextTheme textTheme, String text) {
    return Text(
      text,
      style: textTheme.labelLarge?.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildSignUpLink(BuildContext context, TextTheme textTheme) {
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            'New to Sanlo? ',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          GestureDetector(
            onTap: () => context.pushNamed('signUp'),
            child: Text(
              'Create an account',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
