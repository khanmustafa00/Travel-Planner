import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:travel_planner/listing_type.dart';
import 'package:travel_planner/provider_listing_screen.dart';
import 'package:travel_planner/supabase_service.dart';

const _draftKey = 'provider_listing_draft';

/// The autosave button reads "Save as draft" or, once saved, "Draft saved".
final _saveDraftButton = find.byWidgetPredicate((w) =>
    w is Text && (w.data == 'Save as draft' || w.data == 'Draft saved'));

/// Returns one small JPG every time, like a user choosing a photo.
class _FakePicker extends FilePicker {
  int calls = 0;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    return FilePickerResult([
      PlatformFile(
        name: 'photo$calls.jpg',
        size: 3,
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
    ]);
  }
}

Map<String, Object?> _restaurantDraft() => {
      'type': 'restaurant',
      'step': 2,
      'listingName': 'Old Restaurant Draft',
      'destination': 'Hunza',
      'area': 'Karimabad',
      'cuisine': 'Hunzai',
      'priceRange': 'Budget',
      'menu': [
        {'name': 'Chapshuro', 'description': '', 'price': 600, 'category': 'Mains'},
      ],
    };

Map<String, Object?> _transportDraftAtVehicles() => {
      'type': 'transport',
      'step': 2,
      'serviceType': 'Jeep safari',
      'operatorName': 'K2 Jeeps',
      'baseLocation': 'Skardu',
      'phone': '03001234567',
    };

Future<void> _pumpForm(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const MaterialApp(
    home: ProviderListingScreen(phone: '03001234567'),
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<Map<String, dynamic>?> _storedDraft() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_draftKey);
  return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  group('Add a new listing with a saved draft', () {
    setUp(() => SharedPreferences.setMockInitialValues(
        {_draftKey: jsonEncode(_restaurantDraft())}));

    testWidgets('opens on the type picker with a Saved Draft card',
        (tester) async {
      await _pumpForm(tester);

      // Not auto-opened: we are on the picker, not in the restaurant wizard.
      expect(find.text('What are you listing?'), findsOneWidget);
      expect(find.text('STEP 2 OF 4'), findsNothing);

      expect(find.byKey(const ValueKey('saved_draft')), findsOneWidget);
      expect(find.text('SAVED DRAFT'), findsOneWidget);
      expect(find.text('Old Restaurant Draft'), findsOneWidget);
      expect(find.text('Restaurant · step 2 of 4'), findsOneWidget);
      expect(find.byKey(const ValueKey('resume_draft')), findsOneWidget);
      expect(find.byKey(const ValueKey('discard_draft')), findsOneWidget);
      for (final t in ListingType.values) {
        expect(find.byKey(ValueKey('type_${t.name}')), findsOneWidget);
      }
    });

    testWidgets('Resume draft reopens the restaurant where it was left',
        (tester) async {
      await _pumpForm(tester);
      await _tap(tester, find.byKey(const ValueKey('resume_draft')));

      expect(find.text('STEP 2 OF 4'), findsOneWidget);
      expect(find.text('Photos'), findsWidgets);
      await _tap(tester, find.text('Back'));
      expect(find.text('Old Restaurant Draft'), findsOneWidget);
    });

    testWidgets('Discard removes the card and the stored draft',
        (tester) async {
      await _pumpForm(tester);
      await _tap(tester, find.byKey(const ValueKey('discard_draft')));

      expect(find.byKey(const ValueKey('saved_draft')), findsNothing);
      expect(await _storedDraft(), isNull);
      for (final t in ListingType.values) {
        expect(find.byKey(ValueKey('type_${t.name}')), findsOneWidget);
      }
    });

    for (final type in [ListingType.guesthouse, ListingType.transport]) {
      testWidgets('choosing ${type.shortLabel} starts a clean, empty form',
          (tester) async {
        await _pumpForm(tester);
        await _tap(tester, find.byKey(ValueKey('type_${type.name}')));

        expect(find.text('STEP 1 OF 4'), findsOneWidget);
        expect(find.text(type.stepTitles.first), findsWidgets);
        expect(find.text('Old Restaurant Draft'), findsNothing);
        expect(find.text('Hunzai'), findsNothing);
        // The old draft is replaced, not silently restored later.
        expect(await _storedDraft(), isNull);

        await _tap(tester, _saveDraftButton);
        final saved = await _storedDraft();
        expect(saved?['type'], type.name);
        expect(saved?['listingName'], '');
        expect(saved?['cuisine'], '');
      });
    }
  });

  group('Transport photos', () {
    late _FakePicker picker;
    final uploaded = <String>[];

    setUp(() {
      SharedPreferences.setMockInitialValues(
          {_draftKey: jsonEncode(_transportDraftAtVehicles())});
      picker = _FakePicker();
      FilePicker.platform = picker;
      uploaded.clear();
      SupabaseDB.uploadOverride = (bytes, ext) async {
        final url = 'https://cdn.test/${uploaded.length + 1}.$ext';
        uploaded.add(url);
        return url;
      };
    });
    tearDown(() => SupabaseDB.uploadOverride = null);

    testWidgets('Add photos uploads, shows thumbnails and saves the URLs',
        (tester) async {
      await _pumpForm(tester);
      await _tap(tester, find.byKey(const ValueKey('resume_draft')));
      expect(find.text('Vehicles'), findsWidgets);

      // Listing photos (gallery + cover), same panel as Stays/Restaurants.
      await _tap(tester, find.text('Add photos'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(picker.calls, 1);
      expect(uploaded, ['https://cdn.test/1.jpg']);
      expect(find.text('Cover'), findsOneWidget);

      await _tap(tester, find.text('Add photos'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Set cover'), findsOneWidget);
      await _tap(tester, find.text('Set cover'));
      expect(find.text('Set cover'), findsOneWidget); // first one now

      // Vehicle photo button really picks and uploads a file.
      await _tap(tester, find.text('Add vehicle photo'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(picker.calls, 3);
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('Add vehicle photo'), findsNothing);

      await _tap(tester, _saveDraftButton);
      final saved = await _storedDraft();
      expect(saved?['photos'],
          ['https://cdn.test/1.jpg', 'https://cdn.test/2.jpg']);
      expect(saved?['coverPhoto'], 1);
      expect((saved?['vehicles'] as List).single['photo'],
          'https://cdn.test/3.jpg');

      // Removing a photo works and keeps the cover index valid.
      await _tap(tester, find.byIcon(Icons.close).first);
      await _tap(tester, _saveDraftButton);
      expect((await _storedDraft())?['photos'], ['https://cdn.test/2.jpg']);
      expect((await _storedDraft())?['coverPhoto'], 0);
    });

    testWidgets('cannot continue without a photo; can once one is added',
        (tester) async {
      await _pumpForm(tester);
      await _tap(tester, find.byKey(const ValueKey('resume_draft')));

      await tester.enterText(
          find.widgetWithText(TextField, 'Toyota Hilux'), 'Land Cruiser');
      await _tap(tester, find.text('Next'));
      expect(find.text('Add at least one photo of your service'),
          findsOneWidget);
      expect(find.text('STEP 2 OF 4'), findsOneWidget);
      // Close the message so it cannot cover the buttons.
      ScaffoldMessenger.of(tester.element(find.text('Next')))
          .removeCurrentSnackBar();
      await tester.pump();

      await _tap(tester, find.text('Add photos'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Cover'), findsOneWidget);
      await _tap(tester, find.text('Next'));
      expect(find.text('STEP 3 OF 4'), findsOneWidget);

      // Routes are checked on step 3, not before.
      await _tap(tester, find.text('Next'));
      expect(find.text('Complete each route with a valid price'),
          findsOneWidget);
      expect(find.text('STEP 3 OF 4'), findsOneWidget);
    });
  });
}
