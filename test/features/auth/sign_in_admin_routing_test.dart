import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sanlo/core/router/app_router.dart';
import 'package:sanlo/core/router/app_routes.dart';
import 'package:sanlo/features/admin/data/repositories/mock_admin_access_repository.dart';
import 'package:sanlo/features/admin/data/repositories/mock_admin_repository.dart';
import 'package:sanlo/features/admin/domain/repositories/admin_access_repository.dart';
import 'package:sanlo/features/admin/domain/repositories/admin_repository.dart';
import 'package:sanlo/features/admin/presentation/widgets/admin_bottom_nav.dart';
import 'package:sanlo/features/auth/domain/entities/auth_user.dart';
import 'package:sanlo/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:sanlo/features/catalog/data/repositories/mock_product_repository.dart';
import 'package:sanlo/features/catalog/domain/repositories/product_repository.dart';

import '../admin/admin_guard_harness.dart';

/// After a successful login on the Sign in screen, an admin lands on the admin
/// dashboard and everyone else on the customer Home.
void main() {
  tearDown(resetAdminGuardRouter);

  /// Opens Sign in, then emits a successful login for [user].
  Future<GoRouter> logIn(WidgetTester tester, AuthUser user) async {
    final StreamController<AuthState> states = StreamController<AuthState>();
    final FakeAuthBloc authBloc = FakeAuthBloc();
    whenListen(authBloc, states.stream, initialState: const AuthState.idle());

    appRouter.go(Routes.signInPath);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: <RepositoryProvider>[
          RepositoryProvider<AdminAccessRepository>.value(
            value: MockAdminAccessRepository(
              admins: const <String, String>{
                'A1DE81s9S0bUwDahQNOBxywdyXi1': 'SANLO THREADS',
              },
            ),
          ),
          RepositoryProvider<AdminRepository>.value(
            value: MockAdminRepository(),
          ),
          RepositoryProvider<ProductRepository>.value(
            value: MockProductRepository(),
          ),
        ],
        child: BlocProvider<AuthBloc>.value(
          value: authBloc,
          child: MaterialApp.router(routerConfig: appRouter),
        ),
      ),
    );
    await tester.pump();

    states.add(AuthState(phase: AuthPhase.authenticated, user: user));
    await tester.pumpAndSettle();
    await states.close();
    return appRouter;
  }

  testWidgets(
    'password login with an unverified email opens the admin dashboard '
    'when admin/<uid> exists',
    (WidgetTester tester) async {
      final GoRouter router = await logIn(
        tester,
        const AuthUser(
          id: 'A1DE81s9S0bUwDahQNOBxywdyXi1',
          email: 'himanshu.kumawat@akasaair.com',
        ),
      );

      expect(currentLocation(router), Routes.adminDashboardPath);
      expect(find.byType(AdminBottomNav), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('non-admin login opens the customer Home', (
    WidgetTester tester,
  ) async {
    final GoRouter router = await logIn(
      tester,
      const AuthUser(id: 'customer-uid', email: 'customer@example.com'),
    );

    expect(currentLocation(router), Routes.homePath);
    expect(find.byType(AdminBottomNav), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
