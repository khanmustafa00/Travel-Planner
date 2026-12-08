import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/mock_data.dart';
import 'package:travel_planner/route_timeline.dart';

MockListing _jeeps({List<Map<String, dynamic>>? routes}) => MockListing(
      id: 'list_jeep',
      providerId: 'p1',
      type: 'transport',
      businessName: 'K2 Jeeps',
      destination: 'Gilgit',
      status: 'approved',
      details: {
        'serviceType': 'Private jeep hire',
        'photos': ['https://cdn/j.jpg'],
        'vehicles': [
          {'name': 'Land Cruiser', 'capacity': 6, 'quantity': 2},
        ],
        'routes': routes ??
            [
              {
                'from': 'Gilgit',
                'to': 'Passu',
                'stops': ['Hunza', 'Attabad Lake'],
                'price': '12000',
                'basis': 'per vehicle',
                'duration': '4 hours',
              },
            ],
      },
    );

TripRequirements _req(List<String> dests) => TripRequirements(
      destinations: dests,
      startDate: DateTime(2026, 12, 14),
      endDate: DateTime(2026, 12, 18),
      groupSize: 4,
      budgetPkr: 80000,
    );

void main() {
  tearDown(MockStore.listings.clear);

  group('RouteLeg', () {
    const leg = RouteLeg(
        from: 'Gilgit', to: 'Passu', stops: ['Hunza', 'Attabad Lake']);

    test('forward sequence is Start → stops → End', () {
      expect(leg.sequence, ['Gilgit', 'Hunza', 'Attabad Lake', 'Passu']);
      expect(leg.label, 'Gilgit → Passu');
    });

    test('reverse sequence is End → Stop 2 → Stop 1 → Start', () {
      final back = leg.flipped();
      expect(back.start, 'Passu');
      expect(back.end, 'Gilgit');
      expect(back.sequence, ['Passu', 'Attabad Lake', 'Hunza', 'Gilgit']);
      expect(back.label, 'Passu → Gilgit');
      expect(back.flipped(), leg);
    });

    test('JSON round trip keeps stops and direction', () {
      final back = leg.flipped();
      final restored = RouteLeg.fromJson(jsonDecode(jsonEncode(back.toJson())));
      expect(restored, back);
      expect(RouteLeg.fromJson(null), isNull);
      expect(RouteLeg.fromJson({'from': 'A'}), isNull);
    });
  });

  group('TransportRoute', () {
    test('old routes without stops still parse', () {
      final r = TransportRoute.fromJson(
          {'from': 'Gilgit', 'to': 'Hunza', 'price': '5000'});
      expect(r.stops, isEmpty);
      expect(r.price, 5000);
      expect(r.leg().sequence, ['Gilgit', 'Hunza']);
    });

    test('touches either end or a stop, any case', () {
      final r = TransportRoute.fromDetails(_jeeps().details).single;
      expect(r.touches('gilgit'), isTrue);
      expect(r.touches('Passu'), isTrue);
      expect(r.touches('Hunza'), isTrue);
      expect(r.touches('Skardu'), isFalse);
    });

    test('reverseFor rides towards the destination / follows trip order', () {
      final r = TransportRoute.fromDetails(_jeeps().details).single;
      expect(reverseFor(r, 'Passu'), isFalse); // arrive at the end
      expect(reverseFor(r, 'Gilgit'), isTrue); // arrive at the start
      expect(reverseFor(r, 'Skardu'), isNull);
      expect(
          reverseFor(r, 'Gilgit', tripDestinations: ['Gilgit', 'Passu']),
          isFalse);
      expect(
          reverseFor(r, 'Gilgit', tripDestinations: ['Passu', 'Gilgit']),
          isTrue);
    });

    test('validateRoute catches bad stops and reversed duplicates', () {
      const ok = TransportRoute(from: 'A', to: 'B', stops: ['C'], price: 1);
      expect(validateRoute(ok, 0, [ok]), isNull);
      const emptyStop =
          TransportRoute(from: 'A', to: 'B', stops: [''], price: 1);
      expect(validateRoute(emptyStop, 0, [emptyStop]), contains('stop'));
      const loop = TransportRoute(from: 'A', to: 'B', stops: ['a'], price: 1);
      expect(validateRoute(loop, 0, [loop]), contains('twice'));
      const back = TransportRoute(from: 'B', to: 'A', price: 1);
      expect(validateRoute(back, 1, [ok, back]), contains('reversed'));
      const noPrice = TransportRoute(from: 'A', to: 'B');
      expect(validateRoute(noPrice, 0, [noPrice]),
          'Complete each route with a valid price');
    });
  });

  group('MockStore.suggestionsFor (bidirectional)', () {
    test('a route surfaces for its start, its end and its stops', () {
      MockStore.listings.add(_jeeps());
      for (final dest in ['Gilgit', 'Passu', 'Hunza']) {
        final opts = MockStore.suggestionsFor(_req([dest]), dest)
            .where((o) => o.type == 'transport')
            .toList();
        expect(opts, hasLength(1), reason: dest);
      }
    });

    test('destination at the start → reversed option with reversed stops',
        () {
      MockStore.listings.add(_jeeps(routes: [
        {
          'from': 'Hunza',
          'to': 'Gilgit',
          'stops': ['Nagar Valley'],
          'price': '9000',
          'basis': 'per vehicle',
        },
      ])..destination = 'Hunza');
      final opt = MockStore.suggestionsFor(_req(['Hunza']), 'Hunza').single;
      expect(opt.route!.reversed, isTrue);
      expect(opt.id, 'list_jeep_Gilgit_Hunza');
      expect(opt.title, 'K2 Jeeps: Gilgit → Hunza');
      expect(opt.route!.sequence, ['Gilgit', 'Nagar Valley', 'Hunza']);
      expect(opt.calculatedTotal, 9000);

      final flipped = opt.withReversedRoute();
      expect(flipped.id, 'list_jeep_Hunza_Gilgit');
      expect(flipped.title, 'K2 Jeeps: Hunza → Gilgit');
      expect(flipped.route!.sequence, ['Hunza', 'Nagar Valley', 'Gilgit']);
    });

    test('ItineraryItem saves the direction and stops', () {
      const leg = RouteLeg(
          from: 'Gilgit',
          to: 'Passu',
          stops: ['Hunza', 'Attabad Lake'],
          reversed: true);
      const item = ItineraryItem(
        destination: 'Gilgit',
        type: 'transport',
        title: 'K2 Jeeps: Passu → Gilgit',
        description: '',
        totalPricePkr: 12000,
        listingId: 'list_jeep',
        route: leg,
      );
      final restored = ItineraryItem.fromJson(
          jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>);
      expect(restored.route, leg);
      expect(restored.route!.sequence,
          ['Passu', 'Attabad Lake', 'Hunza', 'Gilgit']);

      // Items saved before routes were stored load without one.
      final old = ItineraryItem.fromJson({
        'destination': 'Gilgit',
        'type': 'transport',
        'title': 'K2 Jeeps: Gilgit → Hunza',
        'totalPricePkr': 5000,
      });
      expect(old.route, isNull);
    });
  });

  testWidgets('RouteTimeline lists every stop in travel order',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: RouteTimeline(
          leg: RouteLeg(
              from: 'Gilgit',
              to: 'Passu',
              stops: ['Hunza', 'Attabad Lake'],
              reversed: true),
        ),
      ),
    ));
    final texts = tester
        .widgetList<Text>(find.descendant(
            of: find.byKey(const ValueKey('route_timeline')),
            matching: find.byType(Text)))
        .map((t) => t.data)
        .where((t) => !t!.contains(RegExp(r'^(START|END|STOP \d)$')))
        .toList();
    expect(texts, ['Passu', 'Attabad Lake', 'Hunza', 'Gilgit']);
    expect(find.text('STOP 1'), findsOneWidget);
    expect(find.text('END'), findsOneWidget);
  });
}
