import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:travel_planner/listing_type.dart';
import 'package:travel_planner/mock_data.dart';
import 'package:travel_planner/provider_listing_screen.dart';

MockListing _restaurant({
  String status = 'approved',
  List<Map<String, dynamic>>? menu,
}) =>
    MockListing(
      id: 'list_test_rest',
      providerId: 'prov_1',
      type: ListingType.restaurant.name,
      businessName: 'Café de Hunza',
      destination: 'Hunza',
      status: status,
      details: {
        'cuisine': 'Hunza traditional',
        'priceRange': '₨₨',
        'menu': menu ??
            [
              {'name': 'Chapshuro', 'description': '', 'price': 600, 'category': 'Mains'},
              {'name': 'Walnut cake', 'description': '', 'price': 400, 'category': 'Desserts'},
            ],
      },
    );

void main() {
  group('ListingType', () {
    test('has guesthouse, transport and restaurant', () {
      expect(ListingType.values.map((t) => t.name),
          ['guesthouse', 'transport', 'restaurant']);
    });

    test('fromName round-trips every stored value and rejects unknowns', () {
      for (final t in ListingType.values) {
        expect(ListingType.fromName(t.name), t);
      }
      expect(ListingType.fromName('restaurant'), ListingType.restaurant);
      expect(ListingType.fromName('Restaurant'), isNull);
      expect(ListingType.fromName(''), isNull);
      expect(ListingType.fromName(null), isNull);
    });

    test('restaurant labels, icon and wizard steps', () {
      const r = ListingType.restaurant;
      expect(r.label, 'Restaurant');
      expect(r.shortLabel, 'Restaurant');
      expect(r.icon, Icons.restaurant_outlined);
      expect(r.stepTitles,
          ['Restaurant details', 'Photos', 'Menu and prices', 'Review']);
      for (final t in ListingType.values) {
        expect(t.stepTitles, hasLength(4), reason: t.name);
      }
    });

    test('foreign detail keys never strip a type\'s own data', () {
      expect(ListingType.restaurant.foreignDetailKeys,
          containsAll(['rooms', 'vehicles', 'routes']));
      expect(ListingType.restaurant.foreignDetailKeys,
          isNot(anyOf(contains('menu'), contains('cuisine'), contains('priceRange'))));
      expect(ListingType.guesthouse.foreignDetailKeys,
          containsAll(['menu', 'cuisine', 'vehicles']));
      expect(ListingType.guesthouse.foreignDetailKeys, isNot(contains('rooms')));
      expect(ListingType.transport.foreignDetailKeys,
          containsAll(['menu', 'rooms']));
      expect(ListingType.transport.foreignDetailKeys, isNot(contains('vehicles')));
    });
  });

  group('restaurant price range', () {
    test('tiers are plain words with a per-person guide', () {
      expect(kRestaurantPriceRanges, ['Budget', 'Mid-range', 'Premium']);
      expect(priceRangeLabel('Budget'), 'Budget — under PKR 1,000 per person');
      for (final r in kRestaurantPriceRanges) {
        expect(priceRangeLabel(r), isNot(contains('₨')));
      }
    });

    test('normalizes tier names, labels and old rupee-sign values', () {
      for (final r in kRestaurantPriceRanges) {
        expect(normalizePriceRange(r), r);
        expect(normalizePriceRange(priceRangeLabel(r)), r);
      }
      expect(normalizePriceRange('₨'), 'Budget');
      expect(normalizePriceRange('₨₨'), 'Mid-range');
      expect(normalizePriceRange('₨₨₨'), 'Premium');
      expect(normalizePriceRange('cheap'), isNull);
      expect(normalizePriceRange(null), isNull);
    });
  });

  group('validateMenuItems', () {
    Map<String, dynamic> item(String name, int price) =>
        {'name': name, 'description': '', 'price': price, 'category': 'Mains'};

    test('accepts a valid menu', () {
      expect(validateMenuItems([item('Chapshuro', 600), item('Tea', 100)]), isNull);
    });

    test('rejects empty menu, missing name, zero price and duplicates', () {
      expect(validateMenuItems([]), 'Add at least one menu item');
      expect(validateMenuItems([item('  ', 100)]), 'Every menu item needs a name');
      expect(validateMenuItems([item('Tea', 0)]),
          'Every menu item needs a price above 0');
      expect(validateMenuItems([item('Tea', 100), item('tea ', 120)]),
          'Duplicate menu item: tea');
    });
  });

  group('MockListing restaurant', () {
    test('serialises type "restaurant" to Supabase and back', () {
      final l = _restaurant();
      final row = l.toSupabase();
      expect(row['type'], 'restaurant');
      expect(row['details']['menu'], hasLength(2));

      final back = MockListing.fromSupabase(row);
      expect(back.isRestaurant, isTrue);
      expect(back.isGuesthouse, isFalse);
      expect(ListingType.fromName(back.type), ListingType.restaurant);
      expect(back.details['cuisine'], 'Hunza traditional');
      expect(back.menuItems.first['name'], 'Chapshuro');
    });

    test('pricePerPerson averages positive menu prices', () {
      expect(_restaurant().pricePerPerson, 500);
      expect(_restaurant(menu: []).pricePerPerson, 0);
    });

    test('approved restaurants become food suggestions; pending ones do not', () {
      final saved = List<MockListing>.from(MockStore.listings);
      addTearDown(() => MockStore.listings
        ..clear()
        ..addAll(saved));

      final req = TripRequirements(
        destinations: const ['Hunza'],
        startDate: DateTime(2026, 6, 1),
        endDate: DateTime(2026, 6, 3),
        groupSize: 2,
        budgetPkr: 100000,
      );

      MockStore.listings
        ..clear()
        ..add(_restaurant(status: 'pending'));
      expect(MockStore.suggestionsFor(req, 'Hunza').where((o) => o.type == 'food'),
          isEmpty);

      MockStore.listings
        ..clear()
        ..add(_restaurant());
      final food = MockStore.suggestionsFor(req, 'Hunza')
          .where((o) => o.type == 'food')
          .toList();
      expect(food, hasLength(1));
      expect(food.single.title, 'Café de Hunza');
      expect(food.single.basePrice, 500);
    });
  });

  group('Provider listing form', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pumpForm(WidgetTester tester, {MockListing? edit}) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: ProviderListingScreen(phone: '03001234567', editListing: edit),
      ));
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('type picker offers Restaurant and opens the restaurant wizard',
        (tester) async {
      await pumpForm(tester);

      for (final t in ListingType.values) {
        expect(find.byKey(ValueKey('type_${t.name}')), findsOneWidget);
      }
      expect(find.text('Restaurant'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('type_restaurant')));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Restaurant details'), findsWidgets);
      expect(find.text('CUISINE'), findsWidgets);
      expect(find.text('PRICE RANGE'), findsWidgets);
    });

    testWidgets('editing a restaurant listing reopens it as a restaurant',
        (tester) async {
      await pumpForm(tester, edit: _restaurant());

      expect(find.byKey(const ValueKey('type_restaurant')), findsNothing);
      expect(find.text('Restaurant details'), findsWidgets);
      expect(find.text('Café de Hunza'), findsOneWidget);
      expect(find.text('Hunza traditional'), findsOneWidget);
      // The old '₨₨' value is shown as the new tier name.
      expect(find.text(priceRangeLabel('Mid-range')), findsOneWidget);
      expect(find.textContaining('₨'), findsNothing);
    });
  });
}
