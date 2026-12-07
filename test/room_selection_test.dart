import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:travel_planner/mock_data.dart';
import 'package:travel_planner/room_selector_sheet.dart';
import 'package:travel_planner/suggestions_screen.dart';

MockListing _hotel({List<Map<String, dynamic>>? seasons}) => MockListing(
      id: 'list_hotel',
      providerId: 'p1',
      type: 'guesthouse',
      businessName: 'Hunza View Hotel',
      destination: 'Hunza',
      status: 'approved',
      details: {
        'photos': ['https://cdn/a.jpg'],
        'coverPhoto': 0,
        'rooms': [
          {'type': 'Double', 'capacity': 2, 'rooms': 3, 'offSeason': '3000', 'peak': '4000'},
          {'type': 'Family', 'capacity': 4, 'rooms': 2, 'offSeason': '5000', 'peak': '7000'},
          {'type': '', 'capacity': 2, 'rooms': 1, 'offSeason': '900'}, // ignored
        ],
        if (seasons != null) 'seasons': seasons,
      },
    );

final _req = TripRequirements(
  destinations: const ['Hunza'],
  startDate: DateTime(2026, 12, 14),
  endDate: DateTime(2026, 12, 17),
  groupSize: 4,
  budgetPkr: 40000,
);

const _double = RoomSelection(type: 'Double', count: 2, ratePerNight: 3000, capacity: 2);
const _family = RoomSelection(type: 'Family', count: 1, ratePerNight: 5000, capacity: 4);

void main() {
  late List<MockListing> savedListings;
  setUp(() => savedListings = List.of(MockStore.listings));
  tearDown(() => MockStore.listings
    ..clear()
    ..addAll(savedListings));

  group('room maths', () {
    test('line items, total, capacity and summary', () {
      expect(_double.subtotal(3), 18000); // Double × 2 × 3 nights
      expect(_family.subtotal(3), 15000);
      expect(roomsTotal([_double, _family], 3), 33000);
      expect(roomsCapacity([_double, _family]), 8);
      expect(roomSummary([_double, _family], 3), '2× Double, 1× Family · 3 nights');
      expect(roomSummary([_double.withCount(0)], 3), '');
    });

    test('offers come from the listing; peak dates use peak rates', () {
      final offers = RoomOffer.fromDetails(_hotel().details);
      expect(offers.map((o) => o.type), ['Double', 'Family']);
      expect(offers.first.available, 3);

      final peaky = _hotel(seasons: [
        {'name': 'Winter', 'start': '2026-12-10', 'end': '2026-12-20'},
      ]).details;
      expect(RoomOffer.isPeak(peaky, DateTime(2026, 12, 14)), isTrue);
      expect(RoomOffer.isPeak(peaky, DateTime(2026, 12, 21)), isFalse);
      expect(offers.last.rateFor(peak: true), 7000);
      expect(offers.last.rateFor(peak: false), 5000);
    });

    test('default choice: cheapest type, enough rooms for the group', () {
      final offers = RoomOffer.fromDetails(_hotel().details);
      expect(defaultRoomSelection(offers, 4), [_double]);
      // 9 guests need 5 doubles but only 3 exist.
      expect(defaultRoomSelection(offers, 9).single.count, 3);
    });
  });

  test('suggestions show ONE card per property, priced "From"', () {
    MockStore.listings
      ..clear()
      ..add(_hotel());
    final stays = MockStore.suggestionsFor(_req, 'Hunza')
        .where((o) => o.type == 'accommodation')
        .toList();
    expect(stays, hasLength(1));
    final h = stays.single;
    expect(h.title, 'Hunza View Hotel');
    expect(h.priceLabel, startsWith('From PKR 3'));
    expect(h.roomOffers, hasLength(2));
    expect(h.calculatedTotal, roomsTotal(h.selectedRooms, h.nights));

    final picked = h.withRooms([_double, _family, _family.withCount(0)]);
    expect(picked.selectedRooms, [_double, _family]);
    expect(picked.calculatedTotal, 11000 * h.nights); // 2×3,000 + 1×5,000 per night
  });

  group('room breakdown persists', () {
    final trip = SavedItinerary(
      id: 'trip1',
      title: 'Hunza trip',
      destinations: const ['Hunza'],
      startDate: DateTime(2026, 12, 14),
      endDate: DateTime(2026, 12, 17),
      groupSize: 4,
      budgetPkr: 40000,
      savedAt: DateTime(2026, 12, 7),
      items: const [
        ItineraryItem(
          destination: 'Hunza',
          type: 'guesthouse',
          title: 'Hunza View Hotel',
          description: '',
          totalPricePkr: 33000,
          listingId: 'list_hotel',
          selectedRooms: [_double, _family],
          nights: 3,
        ),
      ],
    );

    void expectRooms(SavedItinerary t) {
      final item = t.items.single;
      expect(item.totalPricePkr, 33000);
      expect(item.listingId, 'list_hotel');
      expect(item.nights, 3);
      expect(item.selectedRooms, [_double, _family]);
      expect(item.roomSummaryText, '2× Double, 1× Family · 3 nights');
    }

    test('Supabase items JSONB round trip', () {
      final row = jsonDecode(jsonEncode(trip.toSupabase())) as Map<String, dynamic>;
      final items = row['items'] as List;
      expect((items.single as Map)['selectedRooms'], [
        {'type': 'Double', 'count': 2, 'ratePerNight': 3000, 'capacity': 2},
        {'type': 'Family', 'count': 1, 'ratePerNight': 5000, 'capacity': 4},
      ]);
      expectRooms(SavedItinerary.fromSupabase(row));
    });

    test('SharedPreferences cache round trip (same codec MockStore uses)', () {
      final cached = jsonEncode(trip.toJson());
      expectRooms(SavedItinerary.fromJson(jsonDecode(cached) as Map<String, dynamic>));
    });
  });

  group('room selector sheet', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      required int other,
      required int budget,
      required ValueChanged<List<RoomSelection>> onConfirm,
    }) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
      final offers = RoomOffer.fromDetails(_hotel().details);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RoomSelectorSheet(
            option: SuggestionOption(
              id: 'list_hotel',
              type: 'accommodation',
              destination: 'Hunza',
              title: 'Hunza View Hotel',
              description: '',
              basePrice: 3000,
              priceLabel: 'From PKR 3k / night',
              calculatedTotal: 0,
              roomOffers: offers,
              nights: 3,
            ),
            groupSize: 4,
            budgetPkr: budget,
            otherSelectedTotal: other,
            isSelected: false,
            onConfirm: onConfirm,
            onRemove: () {},
          ),
        ),
      ));
    }

    String text(WidgetTester t, String key) =>
        (t.widget(find.byKey(ValueKey(key))) as Text).data!;

    testWidgets('steppers drive live line items and budget', (tester) async {
      List<RoomSelection>? confirmed;
      await pumpSheet(tester,
          other: 5000, budget: 40000, onConfirm: (r) => confirmed = r);

      final confirm = find.byKey(const ValueKey('room_sheet_confirm'));
      expect(tester.widget<ButtonStyleButton>(confirm).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('plus_Family')));
      await tester.pump();
      // 1 Family sleeps 4 of 4: no warning.
      expect(find.byKey(const ValueKey('capacity_warning')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('plus_Double')));
      await tester.tap(find.byKey(const ValueKey('plus_Double')));
      await tester.pump();

      expect(text(tester, 'count_Double'), '2');
      expect(text(tester, 'line_label_Double'), 'Double × 2 × 3 nights');
      expect(text(tester, 'line_total_Double'), '= PKR 18k');
      expect(text(tester, 'line_label_Family'), 'Family × 1 × 3 nights');
      expect(text(tester, 'line_total_Family'), '= PKR 15k');
      expect(text(tester, 'stay_total'), 'PKR 33k');
      // 40,000 − 5,000 other − 33,000 = 2,000 left.
      expect(text(tester, 'budget_status'), 'PKR 2k of budget remaining');

      await tester.tap(find.byKey(const ValueKey('plus_Double')));
      await tester.pump();
      // 3 doubles × 3,000 × 3 = 27,000 → 42,000 + 5,000 other: over by 7,000.
      expect(text(tester, 'budget_status'), 'Over budget by PKR 7k');
      // Only 3 doubles exist.
      final plus = find.byKey(const ValueKey('plus_Double'));
      expect(tester.widget<IconButton>(plus).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('minus_Family')));
      await tester.tap(find.byKey(const ValueKey('minus_Double')));
      await tester.tap(find.byKey(const ValueKey('minus_Double')));
      await tester.pump();
      // 1 Double sleeps 2 of 4.
      expect(find.byKey(const ValueKey('capacity_warning')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('plus_Double')));
      await tester.tap(find.byKey(const ValueKey('plus_Family')));
      await tester.pump();
      await tester.tap(confirm);
      await tester.pump();
      expect(confirmed, [_double, _family]);
    });
  });

  testWidgets('Suggestions: one hotel card, choose rooms, card shows them',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    MockStore.listings
      ..clear()
      ..add(_hotel());

    await tester.pumpWidget(
        MaterialApp(home: SuggestionsScreen(requirements: _req)));
    await tester.pumpAndSettle();

    expect(find.text('Hunza View Hotel'), findsOneWidget);
    expect(find.byKey(const ValueKey('room_types')), findsOneWidget);
    await tester.tap(find.text('View Rooms & Add'));
    await tester.pumpAndSettle();

    // Default: 2 Doubles for 4 guests. Add a Family room as well.
    expect((tester.widget(find.byKey(const ValueKey('count_Double'))) as Text).data, '2');
    await tester.tap(find.byKey(const ValueKey('plus_Family')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('room_sheet_confirm')));
    await tester.pumpAndSettle();

    final summary = tester.widget<Text>(find.byKey(const ValueKey('card_room_summary')));
    expect(summary.data, startsWith('2× Double, 1× Family · '));
    expect(find.text('Added · Edit Rooms'), findsOneWidget);
  });
}
