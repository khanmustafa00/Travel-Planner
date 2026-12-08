import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/mock_data.dart';
import 'package:travel_planner/transport_finder.dart';

MockListing _coach() => MockListing(
      id: 'list_coach',
      providerId: 'p1',
      type: 'transport',
      businessName: 'Ghizer Coaches',
      destination: 'Gilgit',
      status: 'approved',
      details: {
        'routes': [
          {
            'from': 'Gilgit',
            'to': 'Gupis',
            'stops': ['Gahkuch', 'Singal'],
            'price': '1500',
            'basis': 'per seat',
          },
        ],
      },
    );

void main() {
  tearDown(MockStore.listings.clear);

  group('reverseForTrip', () {
    const r = TransportRoute(
        from: 'Gilgit', to: 'Gupis', stops: ['Gahkuch', 'Singal'], price: 1);

    test('start at the route end → ridden backward (Gupis → Gilgit)', () {
      expect(reverseForTrip(r, start: 'Gupis'), isTrue);
      expect(r.leg(reverse: true).sequence,
          ['Gupis', 'Singal', 'Gahkuch', 'Gilgit']);
    });

    test('start at the route start or a stop → forward', () {
      expect(reverseForTrip(r, start: 'gilgit'), isFalse);
      expect(reverseForTrip(r, start: 'Gahkuch'), isFalse);
    });

    test('only a destination → ride towards it', () {
      expect(reverseForTrip(r, end: 'Gilgit'), isTrue);
      expect(reverseForTrip(r, end: 'Gupis'), isFalse);
    });

    test('start and destination decide the direction, stops included', () {
      expect(reverseForTrip(r, start: 'Gupis', end: 'Gilgit'), isTrue);
      expect(reverseForTrip(r, start: 'Singal', end: 'Gahkuch'), isTrue);
      expect(reverseForTrip(r, start: 'Gahkuch', end: 'Gupis'), isFalse);
    });

    test('places off the route, same place or nothing → no match', () {
      expect(reverseForTrip(r, start: 'Skardu'), isNull);
      expect(reverseForTrip(r, start: 'Gilgit', end: 'Skardu'), isNull);
      expect(reverseForTrip(r, start: 'Gupis', end: 'gupis'), isNull);
      expect(reverseForTrip(r), isNull);
    });
  });

  test('MockStore.routeMatches returns the reversed leg', () {
    MockStore.listings.add(_coach());
    final m = MockStore.routeMatches(start: 'Gupis', end: 'Gilgit').single;
    expect(m.leg.label, 'Gupis → Gilgit');
    expect(MockStore.routeMatches(start: 'Gupis', end: 'Skardu'), isEmpty);
  });

  testWidgets('Start / Destination search lists the route in the right '
      'direction', (tester) async {
    MockStore.listings.add(_coach());
    final start = TextEditingController();
    final end = TextEditingController();
    addTearDown(start.dispose);
    addTearDown(end.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => TransportFinder(
            startCtrl: start,
            endCtrl: end,
            onChanged: () => setState(() {}),
            chosen: const {},
            onToggle: (_) {},
            child: const Text('all transport'),
          ),
        ),
      ),
    ));
    expect(find.text('all transport'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('ride_start')), 'Gup');
    await tester.pumpAndSettle();
    expect(find.text('Gupis'), findsWidgets); // suggestion
    await tester.tap(find.text('Gupis').last);
    await tester.pumpAndSettle();

    expect(find.text('Gupis → Gilgit'), findsOneWidget);
    expect(find.text('all transport'), findsNothing);
    // The listing's photo is shown on the ride card.
    expect(find.byKey(const ValueKey('ride_photo')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('ride_end')), 'Singal');
    await tester.pumpAndSettle();
    expect(find.text('Gupis → Gilgit'), findsOneWidget);
    expect(find.text('Board at Gupis · get off at Singal'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('ride_end')), 'Skardu');
    await tester.pumpAndSettle();
    expect(find.text('No transport goes from Gupis to Skardu yet.'),
        findsOneWidget);
  });
}
