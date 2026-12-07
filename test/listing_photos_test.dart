import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:travel_planner/listing_photo.dart';
import 'package:travel_planner/mock_data.dart';
import 'package:travel_planner/provider_listing_screen.dart';

MockListing _hotel({List<String> photos = const [], int cover = 0}) =>
    MockListing(
      id: 'list_hotel',
      providerId: 'p1',
      type: 'guesthouse',
      businessName: 'Hunza View Hotel',
      destination: 'Hunza',
      status: 'approved',
      details: {
        'photos': photos,
        'coverPhoto': cover,
        'rooms': [
          {'type': 'Single', 'capacity': 2, 'rooms': 1, 'offSeason': '1000', 'peak': '1500'},
        ],
      },
    );

final _req = TripRequirements(
  destinations: const ['Hunza'],
  startDate: DateTime(2026, 12, 14),
  endDate: DateTime(2026, 12, 16),
  groupSize: 2,
  budgetPkr: 50000,
);

void main() {
  group('Only uploaded photos are ever used', () {
    late List<MockListing> saved;
    setUp(() => saved = List.of(MockStore.listings));
    tearDown(() => MockStore.listings
      ..clear()
      ..addAll(saved));

    test('a listing with no photos has no image at all', () {
      final l = _hotel();
      expect(l.galleryImages, isEmpty);
      expect(l.imageUrl, isNull);
    });

    test('gallery is the uploaded photos with the cover first', () {
      final l = _hotel(photos: ['https://cdn/a.jpg', 'https://cdn/b.jpg', 'https://cdn/c.jpg'], cover: 2);
      expect(l.galleryImages,
          ['https://cdn/c.jpg', 'https://cdn/a.jpg', 'https://cdn/b.jpg']);
      expect(l.imageUrl, 'https://cdn/c.jpg');
    });

    test('Get Itinerary options show the listing\'s own cover photo', () {
      MockStore.listings
        ..clear()
        ..add(_hotel(photos: ['https://cdn/a.jpg', 'https://cdn/b.jpg'], cover: 1));
      final stay = MockStore.suggestionsFor(_req, 'Hunza')
          .singleWhere((o) => o.type == 'accommodation');
      expect(stay.imageUrl, 'https://cdn/b.jpg');
      expect(stay.listingId, 'list_hotel');

      MockStore.listings
        ..clear()
        ..add(_hotel());
      final bare = MockStore.suggestionsFor(_req, 'Hunza')
          .singleWhere((o) => o.type == 'accommodation');
      expect(bare.imageUrl, isNull);
    });

    test('saved trip items keep the real photo and follow the listing', () {
      MockStore.listings
        ..clear()
        ..add(_hotel(photos: ['https://cdn/new.jpg']));
      const item = ItineraryItem(
        destination: 'Hunza',
        type: 'guesthouse',
        title: 'Hunza View Hotel — Single',
        description: '',
        totalPricePkr: 4000,
        listingId: 'list_hotel',
        photoUrl: 'https://cdn/old.jpg',
      );
      expect(item.imageUrl, 'https://cdn/new.jpg');
      final back = ItineraryItem.fromJson(item.toJson());
      expect(back.photoUrl, 'https://cdn/old.jpg');

      MockStore.listings.clear(); // listing gone: fall back to saved photo
      expect(back.imageUrl, 'https://cdn/old.jpg');
      const none = ItineraryItem(
          destination: 'Hunza', type: 'guesthouse', title: 'x',
          description: '', totalPricePkr: 0);
      expect(none.imageUrl, isNull);
    });
  });

  testWidgets('ListingPhoto shows no picture when nothing was uploaded',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SizedBox(
        width: 200,
        height: 120,
        child: ListingPhoto(url: null, icon: Icons.hotel_outlined),
      ),
    ));
    expect(find.byType(Image), findsNothing);
    expect(find.byKey(const ValueKey('listing_photo_placeholder')),
        findsOneWidget);
    expect(find.byIcon(Icons.hotel_outlined), findsOneWidget);
  });

  group('At least one photo is required', () {
    Future<void> openDraftAtPhotos(
        WidgetTester tester, Map<String, Object?> draft) async {
      SharedPreferences.setMockInitialValues(
          {'provider_listing_draft': jsonEncode(draft)});
      tester.view.physicalSize = const Size(430, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(
        home: ProviderListingScreen(phone: '03001234567'),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('resume_draft')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('STEP 2 OF 4'), findsOneWidget);
    }

    Future<void> pressNext(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Next'));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('Stays cannot continue without a photo', (tester) async {
      await openDraftAtPhotos(tester, {
        'type': 'guesthouse',
        'step': 2,
        'listingName': 'Hunza View Hotel',
        'destination': 'Hunza',
        'area': 'Karimabad',
      });
      await pressNext(tester);
      expect(find.text('Add at least one photo of your service'),
          findsOneWidget);
      expect(find.text('STEP 2 OF 4'), findsOneWidget);
    });

    testWidgets('Food cannot continue without a photo', (tester) async {
      await openDraftAtPhotos(tester, {
        'type': 'restaurant',
        'step': 2,
        'listingName': 'Cafe',
        'destination': 'Hunza',
        'area': 'Karimabad',
        'cuisine': 'Hunzai',
      });
      await pressNext(tester);
      expect(find.text('Add at least one photo of your service'),
          findsOneWidget);
      expect(find.text('STEP 2 OF 4'), findsOneWidget);
    });

    testWidgets('Food continues once a photo is uploaded', (tester) async {
      await openDraftAtPhotos(tester, {
        'type': 'restaurant',
        'step': 2,
        'listingName': 'Cafe',
        'destination': 'Hunza',
        'area': 'Karimabad',
        'cuisine': 'Hunzai',
        'photos': ['https://cdn/cafe.jpg'],
      });
      await pressNext(tester);
      expect(find.text('STEP 3 OF 4'), findsOneWidget);
    });
  });
}
