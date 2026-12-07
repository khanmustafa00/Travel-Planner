import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/google_auth_service.dart';
import 'package:travel_planner/login_screen.dart';
import 'package:travel_planner/signup_screen.dart';
import 'package:travel_planner/user_role.dart';

// GoogleAuthService.signInOverride stands in for Google + Supabase, which
// are not available in tests.
void main() {
  tearDown(() => GoogleAuthService.signInOverride = null);

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: home));
  }

  Future<void> tapGoogle(WidgetTester tester) async {
    final button = find.text('Continue with Google');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('login: cancelling shows a quiet SnackBar, button usable again',
      (tester) async {
    GoogleAuthService.signInOverride =
        (_) async => const GoogleSignInCancelled();
    await pump(tester, const LoginScreen());
    await tapGoogle(tester);

    expect(find.text('Google sign-in cancelled.'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget); // not stuck
  });

  testWidgets('login: a failure shows its message', (tester) async {
    GoogleAuthService.signInOverride =
        (_) async => const GoogleSignInFailure('Boom from Google');
    await pump(tester, const LoginScreen());
    await tapGoogle(tester);

    expect(find.text('Boom from Google'), findsOneWidget);
  });

  testWidgets('sign-up: Google button asks for the terms first', (
    tester,
  ) async {
    var called = false;
    GoogleAuthService.signInOverride = (_) async {
      called = true;
      return const GoogleSignInCancelled();
    };
    await pump(tester, const SignupScreen(role: UserRole.serviceProvider));
    await tapGoogle(tester);

    expect(find.text('Please accept the terms to continue'), findsOneWidget);
    expect(called, isFalse);
  });
}
