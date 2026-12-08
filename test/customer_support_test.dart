import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/customer_support_screen.dart';
import 'package:travel_planner/supabase_service.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(body: CustomerSupportTab()),
  ));
}

Finder _input(String key) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.byType(TextFormField));

void main() {
  group('SupportValidate', () {
    test('name is required', () {
      expect(SupportValidate.name(''), 'Name is required');
      expect(SupportValidate.name('   '), 'Name is required');
      expect(SupportValidate.name('Ali'), isNull);
    });

    test('email needs a basic valid shape', () {
      expect(SupportValidate.email(''), 'Email is required');
      expect(SupportValidate.email('ali@'), 'Enter a valid email address');
      expect(SupportValidate.email('ali@example'), 'Enter a valid email address');
      expect(SupportValidate.email(' ali@example.com '), isNull);
    });

    test('message is required and capped', () {
      expect(SupportValidate.message(''), 'Please describe your query');
      expect(SupportValidate.message('Help with my booking'), isNull);
      expect(SupportValidate.message('x' * 5001), contains('5000'));
    });
  });

  group('CustomerSupportTab', () {
    tearDown(() => SupabaseDB.invokeOverride = null);

    testWidgets('shows errors and sends nothing when the form is empty',
        (tester) async {
      var calls = 0;
      SupabaseDB.invokeOverride = (_, __) async {
        calls++;
        return {'ok': true};
      };
      await _pump(tester);
      await tester.tap(find.byKey(const ValueKey('support_submit')));
      await tester.pump();
      expect(find.text('Name is required'), findsOneWidget);
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Please describe your query'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('valid form → loading → success, sends the trimmed query',
        (tester) async {
      String? fn;
      Map<String, dynamic>? sent;
      SupabaseDB.invokeOverride = (name, body) async {
        fn = name;
        sent = body;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return {'ok': true, 'id': 'q1', 'emailed': true};
      };
      await _pump(tester);
      await tester.enterText(_input('support_name'), ' Ali Khan ');
      await tester.enterText(_input('support_email'), 'ali@example.com');
      await tester.enterText(_input('support_message'), 'Is Babusar open?');
      await tester.tap(find.byKey(const ValueKey('support_submit')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      expect(fn, 'support_query');
      expect(sent, {
        'name': 'Ali Khan',
        'email': 'ali@example.com',
        'message': 'Is Babusar open?',
      });
      expect(find.byKey(const ValueKey('support_success')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('a failed send shows the error and lets you retry',
        (tester) async {
      SupabaseDB.invokeOverride =
          (_, __) async => {'ok': false, 'error': 'Server down'};
      await _pump(tester);
      await tester.enterText(_input('support_name'), 'Ali');
      await tester.enterText(_input('support_email'), 'ali@example.com');
      await tester.enterText(_input('support_message'), 'Hello');
      await tester.tap(find.byKey(const ValueKey('support_submit')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('support_error')), findsOneWidget);
      expect(find.textContaining('Server down'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
