import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/login_screen.dart';
import 'package:travel_planner/signup_screen.dart';
import 'package:travel_planner/user_role.dart';

// The Web Client ID is still the placeholder in tests, so tapping the button
// stops with a SnackBar before any Google / Supabase call.
void main() {
  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: home));
  }

  testWidgets('login screen: Continue with Google shows a clear SnackBar', (
    tester,
  ) async {
    await pump(tester, const LoginScreen());
    final button = find.text('Continue with Google');
    expect(button, findsOneWidget);

    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.textContaining('not set up yet'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget); // not stuck
  });

  testWidgets('sign-up screen: Google button asks for the terms first', (
    tester,
  ) async {
    await pump(tester, const SignupScreen(role: UserRole.traveler));
    final button = find.text('Continue with Google');
    expect(button, findsOneWidget);

    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Please accept the terms to continue'), findsOneWidget);
  });
}
