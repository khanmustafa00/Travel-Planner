import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/auth_landing_screen.dart';

// The full TravelPlannerApp needs a live Supabase client, so this smoke test
// starts at the landing screen, which is what TravelPlannerApp shows when
// nobody is signed in.
void main() {
  testWidgets('landing screen displays and opens the login screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AuthLandingScreen()));

    expect(find.text('Travel Planner'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);

    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('WELCOME BACK'), findsOneWidget);
    expect(find.text('EMAIL'), findsOneWidget);
  });
}
