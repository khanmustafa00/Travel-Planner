import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/autocomplete_search_field.dart';
import 'package:travel_planner/mock_data.dart';

void main() {
  group('matchSuggestions', () {
    test('"P" lists destinations starting with P first, case-insensitive', () {
      final hits = matchStrings('P', kAllDestinations);
      expect(hits.take(2), ['Passu', 'Phander Valley']);
      expect(matchStrings('p', kAllDestinations).take(2),
          ['Passu', 'Phander Valley']);
    });

    test('prefix beats word start beats substring', () {
      final hits = matchStrings('la', ['Satpara Lake', 'Lahore', 'Kalam']);
      expect(hits, ['Lahore', 'Satpara Lake', 'Kalam']);
    });

    test('single letter does not match mid-word', () {
      expect(matchStrings('a', ['Hunza', 'Passu']), isEmpty);
    });

    test('empty / no-match queries give nothing', () {
      expect(matchStrings('', kAllDestinations), isEmpty);
      expect(matchStrings('   ', kAllDestinations), isEmpty);
      expect(matchStrings('zzz', kAllDestinations), isEmpty);
    });

    test('respects the limit and drops duplicate labels', () {
      expect(matchStrings('s', kAllDestinations, limit: 3).length, 3);
      expect(matchStrings('hun', ['Hunza', 'hunza', 'Hunza']), ['Hunza']);
    });
  });

  group('AutocompleteSearchField', () {
    Future<List<String>> pump(WidgetTester tester) async {
      final picked = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AutocompleteSearchField(
              fieldKey: const ValueKey('field'),
              suggestions: () => kAllDestinations.map(SearchSuggestion.new),
              onSelected: (s) => picked.add(s.label),
            ),
          ),
        ),
      ));
      return picked;
    }

    testWidgets('typing shows matching suggestions; tap selects',
        (tester) async {
      final picked = await pump(tester);
      await tester.enterText(find.byKey(const ValueKey('field')), 'p');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('search_suggestions')), findsOneWidget);
      expect(find.text('Passu'), findsOneWidget);
      expect(find.text('Phander Valley'), findsOneWidget);
      expect(find.text('Hunza'), findsNothing);

      await tester.tap(find.text('Phander Valley'));
      await tester.pumpAndSettle();
      expect(picked, ['Phander Valley']);
      expect(find.byKey(const ValueKey('search_suggestions')), findsNothing);
    });

    testWidgets('arrow keys + Enter select', (tester) async {
      final picked = await pump(tester);
      await tester.tap(find.byKey(const ValueKey('field')));
      await tester.enterText(find.byKey(const ValueKey('field')), 'P');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(picked, ['Phander Valley']);
    });

    testWidgets('no-match state and clear button', (tester) async {
      final picked = await pump(tester);
      await tester.enterText(find.byKey(const ValueKey('field')), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('No matches for "xyz"'), findsOneWidget);
      await tester.tap(find.text('No matches for "xyz"'));
      await tester.pumpAndSettle();
      expect(picked, isEmpty);

      await tester.tap(find.byKey(const ValueKey('search_clear')));
      await tester.pumpAndSettle();
      final field =
          tester.widget<TextField>(find.byKey(const ValueKey('field')));
      expect(field.controller!.text, isEmpty);
      expect(find.byKey(const ValueKey('search_clear')), findsNothing);
    });
  });
}
