import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:uuid/uuid.dart';

import 'room_selection.dart';
import 'supabase_service.dart';
import 'transport_route.dart';

export 'room_selection.dart';
export 'transport_route.dart';

// ─────────────────────────────────────────────
// All destinations – Gilgit-Baltistan & KPK
// ─────────────────────────────────────────────

const List<String> kAllDestinations = [
  // GB – Hunza & Nagar
  'Hunza', 'Passu', 'Attabad Lake', 'Nagar Valley', 'Gojal',
  // GB – Gilgit
  'Gilgit', 'Naltar Valley', 'Bagrot Valley',
  // GB – Ghizer
  'Phander Valley', 'Yasin Valley', 'Gupis',
  // GB – Skardu / Baltistan
  'Skardu', 'Shigar', 'Khaplu', 'Deosai', 'Satpara Lake', 'Shangrila',
  'Katpana Desert', 'Manthokha Waterfall',
  // GB – Astore
  'Fairy Meadows', 'Rama Meadows', 'Rupal Valley',
  // KPK – Swat
  'Swat', 'Kalam', 'Ushu Forest', 'Mahodand Lake', 'Malam Jabba', 'Madyan',
  // KPK – Chitral
  'Chitral', 'Kalash Valleys', 'Mastuj', 'Shandur Pass',
  // KPK – Kaghan
  'Naran-Kaghan', 'Lulusar Lake', 'Shogran',
  // KPK – Dir
  'Kumrat Valley',
  // Passes
  'Khunjerab Pass', 'Babusar Top',
];

const Map<String, List<String>> kDestinationRegions = {
  'Hunza & Nagar': ['Hunza', 'Passu', 'Attabad Lake', 'Nagar Valley', 'Gojal'],
  'Gilgit': ['Gilgit', 'Naltar Valley', 'Bagrot Valley'],
  'Ghizer': ['Phander Valley', 'Yasin Valley', 'Gupis'],
  'Skardu / Baltistan': ['Skardu', 'Shigar', 'Khaplu', 'Deosai', 'Satpara Lake', 'Shangrila', 'Katpana Desert', 'Manthokha Waterfall'],
  'Astore': ['Fairy Meadows', 'Rama Meadows', 'Rupal Valley'],
  'Swat': ['Swat', 'Kalam', 'Ushu Forest', 'Mahodand Lake', 'Malam Jabba', 'Madyan'],
  'Chitral': ['Chitral', 'Kalash Valleys', 'Mastuj', 'Shandur Pass'],
  'Kaghan Valley': ['Naran-Kaghan', 'Lulusar Lake', 'Shogran'],
  'Dir': ['Kumrat Valley'],
  'Passes': ['Khunjerab Pass', 'Babusar Top'],
};

// ─────────────────────────────────────────────
// Trip requirements (traveler input)
// ─────────────────────────────────────────────

class TripRequirements {
  const TripRequirements({
    required this.destinations,
    required this.startDate,
    required this.endDate,
    required this.groupSize,
    required this.budgetPkr,
  });

  final List<String> destinations;
  final DateTime startDate;
  final DateTime endDate;
  final int groupSize;
  final int budgetPkr;

  int get nights => endDate.difference(startDate).inDays.clamp(1, 999);
  int get nightsPerDest =>
      destinations.isEmpty ? 0 : (nights / destinations.length).ceil();
  int get budgetPerDest =>
      destinations.isEmpty ? 0 : (budgetPkr / destinations.length).round();
}

// ─────────────────────────────────────────────
// Selectable suggestion option
// ─────────────────────────────────────────────

class SuggestionOption {
  const SuggestionOption({
    required this.id,
    required this.type,
    required this.destination,
    required this.title,
    required this.description,
    required this.basePrice,
    required this.priceLabel,
    required this.calculatedTotal,
    this.icon = Icons.hotel_outlined,
    this.menuItems = const [],
    this.listingId,
    this.photoUrl,
    this.roomOffers = const [],
    this.selectedRooms = const [],
    this.nights = 0,
    this.peak = false,
    this.route,
  });

  final String id;

  /// Transport only: the route and the direction it is ridden in.
  final RouteLeg? route;

  /// The listing this option comes from. For transport [id] is a route key
  /// (`<listingId>_<from>_<to>`), so this is what links back to the listing.
  final String? listingId;

  /// Hotel / guesthouse only: every room type the property offers, with the
  /// rate that applies to this trip's dates.
  final List<RoomOffer> roomOffers;

  /// Hotel / guesthouse only: the rooms currently chosen. [calculatedTotal]
  /// is always `roomsTotal(selectedRooms, nights)` for hotels.
  final List<RoomSelection> selectedRooms;

  /// Nights at this destination (hotels).
  final int nights;

  /// Whether this trip starts in one of the hotel's peak periods (peak rates
  /// apply to every room).
  final bool peak;

  /// "2× Double, 1× Family · 3 nights" for hotels, '' otherwise.
  String get roomSummaryText => roomSummary(selectedRooms, nights);

  /// The same hotel with a different room choice; the total follows.
  SuggestionOption withRooms(List<RoomSelection> rooms) => SuggestionOption(
        id: id,
        type: type,
        destination: destination,
        title: title,
        description: description,
        basePrice: basePrice,
        priceLabel: priceLabel,
        calculatedTotal: roomsTotal(rooms, nights),
        icon: icon,
        menuItems: menuItems,
        listingId: listingId,
        photoUrl: photoUrl,
        roomOffers: roomOffers,
        selectedRooms: List.unmodifiable(rooms.where((r) => r.count > 0)),
        nights: nights,
        peak: peak,
        route: route,
      );

  /// Transport only: the same route ridden the other way. It gets the id of
  /// that direction (`<listingId>_<start>_<end>`) and a matching title.
  SuggestionOption withReversedRoute() {
    final leg = route;
    if (leg == null) return this;
    final flipped = leg.flipped();
    final lid = listingId ?? id;
    final name = title.contains(': ') ? title.split(': ').first : title;
    return SuggestionOption(
      id: routeOptionId(lid, flipped),
      type: type,
      destination: destination,
      title: '$name: ${flipped.label}',
      description: description,
      basePrice: basePrice,
      priceLabel: priceLabel,
      calculatedTotal: calculatedTotal,
      icon: icon,
      menuItems: menuItems,
      listingId: listingId,
      photoUrl: photoUrl,
      route: flipped,
    );
  }

  /// The provider's uploaded cover photo, or null when there is none.
  final String? photoUrl;

  final String type; // 'accommodation' | 'transport' | 'food'
  final String destination;
  final String title;
  final String description;
  final int basePrice;
  final String priceLabel;

  /// Pre-computed cost for the whole trip / group size.
  final int calculatedTotal;
  final IconData icon;
  final List<Map<String, dynamic>> menuItems;

  /// Only ever a photo a provider uploaded. Null means no picture is shown.
  String? get imageUrl => photoUrl;
}

// ─────────────────────────────────────────────
// Provider listing
// ─────────────────────────────────────────────

class MockListing {
  MockListing({
    required this.id,
    required this.providerId,
    required this.type,
    required this.businessName,
    required this.destination,
    this.status = 'pending',
    this.rejectionReason,
    required this.details,
  });

  final String id;
  final String providerId;
  final String type; // ListingType.name: 'guesthouse' | 'transport' | 'restaurant'
  String businessName;
  String destination;
  String status; // 'pending' | 'approved' | 'rejected'
  String? rejectionReason;
  final Map<String, dynamic> details;

  bool get isGuesthouse => type == 'guesthouse';
  bool get isRestaurant => type == 'restaurant';

  Map<String, dynamic> toJson() => {
        'id': id,
        'providerId': providerId,
        'type': type,
        'businessName': businessName,
        'destination': destination,
        'status': status,
        'rejectionReason': rejectionReason,
        'details': details,
      };

  factory MockListing.fromSupabase(Map<String, dynamic> r) => MockListing(
        id: r['id'] as String,
        providerId: r['provider_id'] as String,
        type: r['type'] as String,
        businessName: r['business_name'] as String,
        destination: r['destination'] as String,
        status: r['status'] as String? ?? 'pending',
        rejectionReason: r['rejection_reason'] as String?,
        details: (r['details'] as Map<String, dynamic>?) ?? {},
      );

  Map<String, dynamic> toSupabase() => {
        'id': id,
        'provider_id': providerId,
        'type': type,
        'business_name': businessName,
        'destination': destination,
        'status': status,
        'rejection_reason': rejectionReason,
        'details': details,
      };

  factory MockListing.fromJson(Map<String, dynamic> j) => MockListing(
        id: j['id'] as String,
        providerId: j['providerId'] as String,
        type: j['type'] as String,
        businessName: j['businessName'] as String,
        destination: j['destination'] as String,
        status: j['status'] as String? ?? 'pending',
        rejectionReason: j['rejectionReason'] as String?,
        details: (j['details'] as Map<String, dynamic>?) ?? {},
      );

  IconData get icon {
    if (isRestaurant) return Icons.restaurant_outlined;
    if (isGuesthouse) return Icons.hotel_outlined;
    return Icons.directions_car_outlined;
  }

  List<String> get amenities {
    final a = details['amenities'];
    if (a is List) return a.cast<String>();
    if (isGuesthouse) return const ['Mountain View', 'Hot Water', 'Generator'];
    if (isRestaurant) return const ['Dine-in', 'Halal Food', 'Takeaway'];
    return const ['Licensed', 'Experienced Driver'];
  }

  List<Map<String, dynamic>> get menuItems {
    final m = details['menu'];
    if (m is List) {
      return m.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  /// Estimated spend per person for one meal: average menu price.
  int get pricePerPerson {
    final prices = menuItems
        .map((m) => (m['price'] as num?)?.toInt() ?? 0)
        .where((p) => p > 0)
        .toList();
    if (prices.isEmpty) return 0;
    return (prices.reduce((a, b) => a + b) / prices.length).round();
  }

  /// The provider's chosen cover photo, or null when nothing was uploaded.
  String? get imageUrl {
    final photos = galleryImages;
    return photos.isEmpty ? null : photos.first;
  }

  /// Only the photos the provider uploaded (`details.photos`), cover first.
  /// Empty when there are none: the app never fills in stock images.
  List<String> get galleryImages {
    final stored = (details['photos'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .where((url) => url.trim().isNotEmpty)
        .toList();
    final cover = (details['coverPhoto'] as num?)?.toInt() ?? 0;
    if (cover > 0 && cover < stored.length) {
      stored.insert(0, stored.removeAt(cover));
    }
    return stored;
  }

  int get lowestNightPrice {
    if (!isGuesthouse) return 0;
    final rooms = details['rooms'] as List<dynamic>? ?? [];
    int min = 999999;
    for (final r in rooms) {
      final off = int.tryParse(r['offSeason']?.toString() ?? '') ?? 0;
      if (off > 0 && off < min) min = off;
    }
    return min == 999999 ? 0 : min;
  }
}

// ─────────────────────────────────────────────
// Route closure
// ─────────────────────────────────────────────

class RouteClosure {
  RouteClosure({
    required this.id,
    required this.route,
    required this.destination,
    required this.reason,
    required this.start,
    required this.end,
    this.mapUrl,
  });

  String id;
  String route;
  String destination;
  String reason;
  DateTime start;
  DateTime end;
  String? mapUrl;

  bool get isActive {
    final now = DateTime.now();
    return !now.isBefore(start) && !now.isAfter(end);
  }

  bool get isUpcoming => DateTime.now().isBefore(start);

  bool overlaps(DateTime tripStart, DateTime tripEnd) =>
      !end.isBefore(tripStart) && !start.isAfter(tripEnd);

  Map<String, dynamic> toJson() => {
        'id': id,
        'route': route,
        'destination': destination,
        'reason': reason,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'mapUrl': mapUrl,
      };

  factory RouteClosure.fromSupabase(Map<String, dynamic> r) => RouteClosure(
        id: r['id'] as String,
        route: r['route'] as String,
        destination: r['destination'] as String,
        reason: r['reason'] as String,
        start: DateTime.parse(r['start_date'] as String),
        end: DateTime.parse(r['end_date'] as String),
        mapUrl: r['map_url'] as String?,
      );

  Map<String, dynamic> toSupabase() => {
        'id': id,
        'route': route,
        'destination': destination,
        'reason': reason,
        'start_date': start.toIso8601String(),
        'end_date': end.toIso8601String(),
        'map_url': mapUrl,
      };

  factory RouteClosure.fromJson(Map<String, dynamic> j) => RouteClosure(
        id: j['id'] as String,
        route: j['route'] as String,
        destination: j['destination'] as String,
        reason: j['reason'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        mapUrl: j['mapUrl'] as String?,
      );
}

// ─────────────────────────────────────────────
// Saved itinerary
// ─────────────────────────────────────────────

class ItineraryItem {
  const ItineraryItem({
    required this.destination,
    required this.type,
    required this.title,
    required this.description,
    required this.totalPricePkr,
    this.icon = Icons.hotel_outlined,
    this.listingId,
    this.photoUrl,
    this.selectedRooms = const [],
    this.nights = 0,
    this.route,
  });

  final String destination;

  /// Transport only: route, stops and direction as chosen when planning.
  /// Null for other items and for trips saved before routes were stored.
  final RouteLeg? route;
  final String type;
  final String title;
  final String description;
  final int totalPricePkr;
  final IconData icon;
  final String? listingId;

  /// Hotel / guesthouse only: the room types and quantities chosen.
  final List<RoomSelection> selectedRooms;

  /// Nights the [selectedRooms] are booked for.
  final int nights;

  /// "2× Double, 1× Family · 3 nights", or '' when no rooms were saved.
  String get roomSummaryText => roomSummary(selectedRooms, nights);

  /// The listing's uploaded cover photo when the trip was saved.
  final String? photoUrl;

  /// The listing's current uploaded cover photo (or the one saved with the
  /// trip). Null means no picture is shown — never a stock image.
  String? get imageUrl {
    final id = listingId;
    if (id != null) {
      for (final l in MockStore.listings) {
        if (l.id == id) return l.imageUrl ?? photoUrl;
      }
    }
    return photoUrl;
  }

  Map<String, dynamic> toJson() => {
        'destination': destination,
        'type': type,
        'title': title,
        'description': description,
        'totalPricePkr': totalPricePkr,
        if (listingId != null) 'listingId': listingId,
        if (photoUrl != null) 'photoUrl': photoUrl,
        if (selectedRooms.isNotEmpty)
          'selectedRooms': selectedRooms.map((r) => r.toJson()).toList(),
        if (nights > 0) 'nights': nights,
        if (route != null) 'route': route!.toJson(),
      };

  factory ItineraryItem.fromJson(Map<String, dynamic> j) {
    final type = j['type'] as String;
    return ItineraryItem(
      destination: j['destination'] as String,
      type: type,
      title: j['title'] as String,
      description: j['description'] as String? ?? '',
      totalPricePkr: (j['totalPricePkr'] as num).toInt(),
      icon: switch (type) {
        'restaurant' => Icons.restaurant_outlined,
        'transport' => Icons.directions_car_outlined,
        _ => Icons.hotel_outlined,
      },
      listingId: j['listingId'] as String?,
      photoUrl: j['photoUrl'] as String?,
      selectedRooms: RoomSelection.listFromJson(j['selectedRooms']),
      nights: (j['nights'] as num?)?.toInt() ?? 0,
      route: RouteLeg.fromJson(j['route']),
    );
  }
}

class SavedItinerary {
  const SavedItinerary({
    required this.id,
    required this.title,
    required this.destinations,
    required this.startDate,
    required this.endDate,
    required this.groupSize,
    required this.budgetPkr,
    required this.items,
    required this.savedAt,
  });

  final String id;
  final String title;
  final List<String> destinations;
  final DateTime startDate;
  final DateTime endDate;
  final int groupSize;
  final int budgetPkr;
  final List<ItineraryItem> items;
  final DateTime savedAt;

  int get totalCost => items.fold(0, (s, i) => s + i.totalPricePkr);
  int get costPerPerson =>
      groupSize > 0 ? (totalCost / groupSize).ceil() : totalCost;
  bool get overBudget => totalCost > budgetPkr;
  int get nights => endDate.difference(startDate).inDays.clamp(1, 999);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'destinations': destinations,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'groupSize': groupSize,
        'budgetPkr': budgetPkr,
        'items': items.map((i) => i.toJson()).toList(),
        'savedAt': savedAt.toIso8601String(),
      };

  Map<String, dynamic> toSupabase() => {
        'id': id,
        'title': title,
        'destinations': destinations,
        'start_date': startDate.toIso8601String(),
        'end_date': endDate.toIso8601String(),
        'group_size': groupSize,
        'budget_pkr': budgetPkr,
        'items': items.map((i) => i.toJson()).toList(),
        'saved_at': savedAt.toIso8601String(),
      };

  factory SavedItinerary.fromSupabase(Map<String, dynamic> r) => SavedItinerary(
        id: r['id'] as String,
        title: r['title'] as String,
        destinations: List<String>.from(r['destinations'] as List),
        startDate: DateTime.parse(r['start_date'] as String),
        endDate: DateTime.parse(r['end_date'] as String),
        groupSize: (r['group_size'] as num).toInt(),
        budgetPkr: (r['budget_pkr'] as num).toInt(),
        items: (r['items'] as List)
            .cast<Map<String, dynamic>>()
            .map(ItineraryItem.fromJson)
            .toList(),
        savedAt: DateTime.parse(r['saved_at'] as String),
      );

  factory SavedItinerary.fromJson(Map<String, dynamic> j) => SavedItinerary(
        id: j['id'] as String,
        title: j['title'] as String,
        destinations: (j['destinations'] as List).cast<String>(),
        startDate: DateTime.parse(j['startDate'] as String),
        endDate: DateTime.parse(j['endDate'] as String),
        groupSize: (j['groupSize'] as num).toInt(),
        budgetPkr: (j['budgetPkr'] as num).toInt(),
        items: (j['items'] as List)
            .cast<Map<String, dynamic>>()
            .map(ItineraryItem.fromJson)
            .toList(),
        savedAt: DateTime.parse(j['savedAt'] as String),
      );
}

// ─────────────────────────────────────────────
// Central in-memory store (mock backend)
// ─────────────────────────────────────────────

class MockStore {
  MockStore._();

  /// Supabase user id of the signed-in account ('' when signed out).
  static String currentProviderId = '';
  static bool isAdminSession = false;

  static final List<MockListing> listings = [];

  static final List<RouteClosure> closures = [];

  // ── Saved itineraries (in-memory + SharedPreferences) ──

  static final List<SavedItinerary> savedItineraries = [];

  // ── Trip history (removed itineraries) ────
  static final List<SavedItinerary> tripHistory = [];

  // ── Counters ───────────────────────────────

  // IDs are primary keys shared by every device and user, so a per-launch
  // counter would collide (and overwrite / be blocked by RLS). Use UUIDs.
  static const _uuid = Uuid();
  static String nextListingId() => 'list_${_uuid.v4()}';
  static String nextClosureId() => 'cls_${_uuid.v4()}';
  static String nextItineraryId() => 'itin_${_uuid.v4()}';

  // ── Listing persistence (Supabase + SP fallback) ──

  // Local offline caches hold copies of real Supabase rows only. The old
  // 'mock_*' keys held demo seed data from earlier versions and are deleted.
  static const _listingsCacheKey = 'listings_cache_v2';
  static const _closuresCacheKey = 'closures_cache_v2';

  static Future<void> _dropLegacyCaches(SharedPreferences prefs) async {
    await prefs.remove('mock_listings');
    await prefs.remove('mock_closures');
  }

  /// Loads listings from Supabase (the only source of truth). If Supabase is
  /// unreachable, falls back to the last copy of real rows cached on this
  /// device. Returns the error message so the UI can show it.
  static Future<String?> loadListings() async {
    final prefs = await SharedPreferences.getInstance();
    await _dropLegacyCaches(prefs);
    try {
      final rows = await SupabaseDB.fetchListings();
      listings
        ..clear()
        ..addAll(rows.map(MockListing.fromSupabase));
      await prefs.setStringList(_listingsCacheKey,
          listings.map((l) => jsonEncode(l.toJson())).toList());
      return null;
    } catch (e) {
      final raw = prefs.getStringList(_listingsCacheKey) ?? const [];
      listings
        ..clear()
        ..addAll(raw.map((s) =>
            MockListing.fromJson(jsonDecode(s) as Map<String, dynamic>)));
      return e.toString();
    }
  }

  // ── Closures persistence (Supabase + SP fallback) ──

  static Future<void> _cacheClosures() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_closuresCacheKey,
        closures.map((c) => jsonEncode(c.toJson())).toList());
  }

  static Future<String?> loadClosures() async {
    final prefs = await SharedPreferences.getInstance();
    await _dropLegacyCaches(prefs);
    try {
      final rows = await SupabaseDB.fetchClosures();
      closures
        ..clear()
        ..addAll(rows.map(RouteClosure.fromSupabase));
      await _cacheClosures();
      return null;
    } catch (e) {
      final raw = prefs.getStringList(_closuresCacheKey) ?? const [];
      closures
        ..clear()
        ..addAll(raw.map((s) =>
            RouteClosure.fromJson(jsonDecode(s) as Map<String, dynamic>)));
      return e.toString();
    }
  }

  // ── Single-listing persistence ─────────────

  /// Upserts one listing.  Writes SP cache first so the app is consistent
  /// offline, then syncs to Supabase — rethrows any Supabase error so callers
  /// can display it in the UI.
  static Future<void> _saveSingleListing(MockListing l) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_listingsCacheKey,
        listings.map((x) => jsonEncode(x.toJson())).toList());
    await SupabaseDB.upsertListing(l.toSupabase());
  }

  // ── Listing CRUD ───────────────────────────

  static Future<void> addListing(MockListing listing) async {
    if (SupabaseDB.userId == null) {
      throw const AuthException('Please log in before submitting a listing.');
    }
    listings.add(listing);
    await _saveSingleListing(listing);
  }

  static MockListing? _findListing(String id) =>
      listings.where((x) => x.id == id).firstOrNull;

  static Future<void> approveListing(String id) async {
    final l = _findListing(id);
    if (l == null) return;
    l.status = 'approved';
    l.rejectionReason = null;
    await _saveSingleListing(l);
  }

  static Future<void> rejectListing(String id, String reason) async {
    final l = _findListing(id);
    if (l == null) return;
    l.status = 'rejected';
    l.rejectionReason = reason;
    await _saveSingleListing(l);
  }

  static Future<void> resubmitListing(String id) async {
    final l = _findListing(id);
    if (l == null) return;
    l.status = 'pending';
    l.rejectionReason = null;
    await _saveSingleListing(l);
  }

  static Future<void> updateListing(MockListing updated) async {
    final idx = listings.indexWhere((l) => l.id == updated.id);
    if (idx >= 0) {
      listings[idx] = updated;
      await _saveSingleListing(updated);
    }
  }

  // ── Closures CRUD ──────────────────────────

  static Future<void> addClosure(RouteClosure closure) async {
    closures.add(closure);
    await _cacheClosures();
    await SupabaseDB.upsertClosure(closure.toSupabase());
  }

  static Future<void> removeClosure(String id) async {
    closures.removeWhere((c) => c.id == id);
    await _cacheClosures();
    await SupabaseDB.deleteClosure(id);
  }

  // ── Itinerary save/load (Supabase + SP fallback) ──

  // Cache keys scoped by user so different accounts never share local data.
  static String _spItineraryKey() =>
      'saved_itineraries_${SupabaseDB.userId ?? 'anon'}';
  static String _spHistoryKey() =>
      'trip_history_${SupabaseDB.userId ?? 'anon'}';

  static Future<void> saveItinerary(SavedItinerary itinerary) async {
    savedItineraries.removeWhere((i) => i.id == itinerary.id);
    savedItineraries.insert(0, itinerary);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_spItineraryKey(),
        savedItineraries.map((i) => jsonEncode(i.toJson())).toList());
    await SupabaseDB.upsertItinerary(itinerary.toSupabase());
  }

  static Future<String?> loadSavedItineraries() async {
    String? loadError;
    try {
      final rows = await SupabaseDB.fetchItineraries();
      savedItineraries
        ..clear()
        ..addAll(rows.map(SavedItinerary.fromSupabase));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_spItineraryKey(),
          savedItineraries.map((i) => jsonEncode(i.toJson())).toList());
    } catch (e) {
      loadError = e.toString();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_spItineraryKey()) ?? [];
      savedItineraries
        ..clear()
        ..addAll(raw.map((s) =>
            SavedItinerary.fromJson(jsonDecode(s) as Map<String, dynamic>)));
    }
    // tripHistory is local-only, still scoped per user.
    final prefs = await SharedPreferences.getInstance();
    final hist = prefs.getStringList(_spHistoryKey()) ?? [];
    tripHistory
      ..clear()
      ..addAll(hist.map((s) =>
          SavedItinerary.fromJson(jsonDecode(s) as Map<String, dynamic>)));
    return loadError;
  }

  /// Clears in-memory itinerary state. Call on sign-out so the next user
  /// starts with a clean slate before their own load runs.
  static void clearItineraryCache() {
    savedItineraries.clear();
    tripHistory.clear();
  }

  static Future<void> removeItinerary(String id) async {
    final idx = savedItineraries.indexWhere((i) => i.id == id);
    if (idx < 0) return;
    final removed = savedItineraries.removeAt(idx);
    tripHistory.insert(0, removed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_spItineraryKey(),
        savedItineraries.map((i) => jsonEncode(i.toJson())).toList());
    await prefs.setStringList(_spHistoryKey(),
        tripHistory.map((i) => jsonEncode(i.toJson())).toList());
    await SupabaseDB.deleteItinerary(id);
  }

  // ── Filtered helpers ───────────────────────

  static List<MockListing> accommodationFor(String destination) =>
      listings
          .where((l) =>
              l.isGuesthouse &&
              l.destination == destination &&
              l.status == 'approved')
          .toList();

  /// Approved transport based at [destination] or with a route that starts,
  /// ends or stops there (routes work in both directions).
  static List<MockListing> transportFor(String destination) =>
      listings
          .where((l) =>
              l.type == 'transport' &&
              l.status == 'approved' &&
              (l.destination == destination ||
                  TransportRoute.fromDetails(l.details)
                      .any((r) => r.touches(destination))))
          .toList();

  /// Every approved transport route that can take a traveler from [start]
  /// to [end] (either may be empty), in the direction they would ride it.
  /// Routes run both ways and stops count as places to board / get off.
  static List<TransportMatch> routeMatches(
      {String start = '', String end = ''}) {
    final out = <TransportMatch>[];
    for (final l in listings) {
      if (l.type != 'transport' || l.status != 'approved') continue;
      for (final r in TransportRoute.fromDetails(l.details)) {
        final reverse = reverseForTrip(r, start: start, end: end);
        if (reverse == null) continue;
        out.add(TransportMatch(l, r, r.leg(reverse: reverse)));
      }
    }
    out.sort((a, b) => a.route.price.compareTo(b.route.price));
    return out;
  }

  static List<RouteClosure> closuresFor(String destination) =>
      closures.where((c) => c.destination == destination).toList();

  // ── Destination requests ──────────────────────

  static final List<DestinationRequest> destinationRequests = [];

  static Future<void> addDestinationRequest(String name, String providerId) async {
    final existing = destinationRequests.any(
      (r) => r.name.toLowerCase() == name.toLowerCase() && r.status == 'pending',
    );
    if (existing) return;
    final req = DestinationRequest(
      id: 'dreq_${_uuid.v4()}',
      name: name,
      requestedBy: providerId,
    );
    destinationRequests.add(req);
    await _saveDestinationRequest(req);
  }

  static Future<void> approveDestinationRequest(String id) async {
    final req = destinationRequests.where((r) => r.id == id).firstOrNull;
    if (req == null) return;
    req.status = 'approved';
    await _saveDestinationRequest(req);
  }

  static Future<void> rejectDestinationRequest(String id) async {
    final req = destinationRequests.where((r) => r.id == id).firstOrNull;
    if (req == null) return;
    req.status = 'rejected';
    await _saveDestinationRequest(req);
  }

  static Future<void> _saveDestinationRequest(DestinationRequest req) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('destination_requests',
        destinationRequests.map((r) => jsonEncode(r.toJson())).toList());
    await SupabaseDB.upsertDestinationRequest(req.toSupabase());
  }

  static Future<String?> loadDestinationRequests() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final rows = await SupabaseDB.fetchDestinationRequests();
      destinationRequests
        ..clear()
        ..addAll(rows.map(DestinationRequest.fromSupabase));
      await prefs.setStringList('destination_requests',
          destinationRequests.map((r) => jsonEncode(r.toJson())).toList());
      return null;
    } catch (e) {
      final raw = prefs.getStringList('destination_requests');
      if (raw != null && raw.isNotEmpty) {
        destinationRequests
          ..clear()
          ..addAll(raw.map((s) => DestinationRequest.fromJson(
              jsonDecode(s) as Map<String, dynamic>)));
      }
      return e.toString();
    }
  }

  /// kAllDestinations + any extra destinations from approved listings / requests.
  static List<String> get allDestinations {
    final base = List<String>.from(kAllDestinations);
    for (final l in listings) {
      if (l.status == 'approved' && !base.contains(l.destination)) {
        base.add(l.destination);
      }
    }
    for (final r in destinationRequests) {
      if (r.status == 'approved' && !base.contains(r.name)) {
        base.add(r.name);
      }
    }
    return base;
  }

  static int get pendingCount =>
      listings.where((l) => l.status == 'pending').length +
      destinationRequests.where((r) => r.status == 'pending').length;

  static int get activeClosureCount =>
      closures.where((c) => c.isActive).length;

  // ── Build suggestion options for a trip ────

  static List<SuggestionOption> suggestionsFor(
    TripRequirements req,
    String destination,
  ) {
    final options = <SuggestionOption>[];
    final nights = req.nightsPerDest;
    final group = req.groupSize;

    // Accommodation — ONE option per property; rooms are chosen inside it.
    for (final l in accommodationFor(destination)) {
      final option = hotelOption(l,
          destination: destination,
          nights: nights,
          groupSize: group,
          startDate: req.startDate);
      if (option != null) options.add(option);
    }

    // Transport — every route that starts, ends or stops at [destination],
    // ridden in whichever direction fits the trip (see [reverseFor]).
    for (final l in transportFor(destination)) {
      for (final route in TransportRoute.fromDetails(l.details)) {
        final reverse = reverseFor(route, destination,
                tripDestinations: req.destinations) ??
            false;
        final option = transportOption(l, route,
            reverse: reverse, destination: destination, groupSize: group);
        if (option != null) options.add(option);
      }
    }

    // Food — approved restaurant listings from Supabase
    for (final l in restaurantsFor(destination)) {
      final perPerson = l.pricePerPerson;
      if (perPerson <= 0) continue;
      final cuisine = l.details['cuisine'] as String? ?? 'Restaurant';
      final desc = l.details['description'] as String? ?? '';
      options.add(SuggestionOption(
        id: l.id,
        type: 'food',
        destination: destination,
        title: l.businessName,
        description: desc.isEmpty ? cuisine : '$cuisine · $desc',
        basePrice: perPerson,
        priceLabel: 'PKR ${_fmt(perPerson)}/person',
        calculatedTotal: perPerson * group,
        icon: Icons.restaurant_outlined,
        menuItems: l.menuItems,
        listingId: l.id,
        photoUrl: l.imageUrl,
      ));
    }

    return options;
  }

  /// One itinerary option for riding [route] of transport listing [l]
  /// forward or (when [reverse]) End → Start. Null when it has no price.
  static SuggestionOption? transportOption(
    MockListing l,
    TransportRoute route, {
    required bool reverse,
    required String destination,
    required int groupSize,
  }) {
    if (route.price <= 0) return null;
    final svcType = l.details['serviceType'] as String? ?? '';
    final vehicles = l.details['vehicles'] as List<dynamic>? ?? [];
    final vehicleCap = vehicles.isNotEmpty
        ? (vehicles.first['capacity'] as num?)?.toInt() ?? 5
        : 5;
    final perVehicle = route.basis == 'per vehicle';
    final int total = perVehicle
        ? route.price * math.max(1, (groupSize / vehicleCap).ceil()).toInt()
        : route.price * groupSize;
    final dur = route.duration;
    final leg = route.leg(reverse: reverse);
    final n = route.stops.length;
    final via = n == 0 ? '' : ' · $n stop${n == 1 ? '' : 's'}';
    return SuggestionOption(
      id: routeOptionId(l.id, leg),
      type: 'transport',
      destination: destination,
      title: '${l.businessName}: ${leg.label}',
      description: '$svcType${dur.isNotEmpty ? ' · ~$dur' : ''}$via',
      basePrice: route.price,
      priceLabel:
          'PKR ${_fmt(route.price)}/${route.basis}${dur.isNotEmpty ? ' · ~$dur' : ''}',
      calculatedTotal: total,
      icon: perVehicle
          ? Icons.directions_car_outlined
          : Icons.airport_shuttle_outlined,
      listingId: l.id,
      photoUrl: l.imageUrl,
      route: leg,
    );
  }

  /// One itinerary option for a hotel / guesthouse with every room type it
  /// offers, the rates for a stay starting [startDate], and a starting room
  /// choice that sleeps [groupSize]. Null when no room type has a price.
  static SuggestionOption? hotelOption(
    MockListing l, {
    required String destination,
    required int nights,
    required int groupSize,
    required DateTime startDate,
  }) {
    final offers = RoomOffer.fromDetails(l.details);
    if (offers.isEmpty) return null;
    final peak = RoomOffer.isPeak(l.details, startDate);
    final from = offers
        .map((o) => o.rateFor(peak: peak))
        .reduce((a, b) => a < b ? a : b);
    final types = offers.map((o) => o.type).join(' · ');
    final desc = (l.details['description'] as String? ?? '').trim();
    final rooms = defaultRoomSelection(offers, groupSize, peak: peak);
    return SuggestionOption(
      id: l.id,
      type: 'accommodation',
      destination: destination,
      title: l.businessName,
      description: desc.isEmpty ? 'Rooms: $types' : desc,
      basePrice: from,
      priceLabel: 'From PKR ${_fmt(from)} / night',
      calculatedTotal: roomsTotal(rooms, nights),
      icon: Icons.hotel_outlined,
      listingId: l.id,
      photoUrl: l.imageUrl,
      roomOffers: offers,
      selectedRooms: rooms,
      nights: nights,
      peak: peak,
    );
  }

  static String _fmt(int v) {
    if (v >= 1000) {
      final t = v ~/ 1000;
      final r = v % 1000;
      return r == 0 ? '${t}k' : '$t,${r.toString().padLeft(3, '0')}';
    }
    return '$v';
  }

  /// Deterministic colour per destination for gradient placeholder cards.
  static Color destinationColor(String dest) {
    final palette = const [
      Color(0xFF1A6B4A), // deep teal-green
      Color(0xFF1E4976), // dark navy-blue
      Color(0xFF6B3A1A), // burnt sienna
      Color(0xFF4A1A6B), // deep purple
      Color(0xFF1A6B6B), // dark cyan
      Color(0xFF6B1A4A), // deep magenta
      Color(0xFF3A6B1A), // forest green
      Color(0xFF6B4A1A), // warm amber-brown
      Color(0xFF1A4A6B), // steel blue
      Color(0xFF4A6B1A), // olive green
      Color(0xFF6B1A1A), // deep crimson
      Color(0xFF1A1A6B), // indigo
    ];
    int hash = 0;
    for (final c in dest.codeUnits) {
      hash = (hash * 31 + c) & 0x7FFFFFFF;
    }
    return palette[hash % palette.length];
  }

  /// All approved restaurant listings for a destination.
  static List<MockListing> restaurantsFor(String destination) =>
      listings
          .where((l) => l.isRestaurant && l.destination == destination && l.status == 'approved')
          .toList();

}

/// One answer of the Transport tab's Start / Destination search.
class TransportMatch {
  const TransportMatch(this.listing, this.route, this.leg);
  final MockListing listing;
  final TransportRoute route;

  /// [route] in the direction the traveler rides it.
  final RouteLeg leg;
}

// ─────────────────────────────────────────────
// Destination request
// ─────────────────────────────────────────────

class DestinationRequest {
  DestinationRequest({
    required this.id,
    required this.name,
    required this.requestedBy,
    this.status = 'pending',
    DateTime? requestedAt,
  }) : requestedAt = requestedAt ?? DateTime.now();

  final String id;
  final String name;
  final String requestedBy;
  String status; // 'pending' | 'approved' | 'rejected'
  final DateTime requestedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'requestedBy': requestedBy,
    'status': status,
    'requestedAt': requestedAt.toIso8601String(),
  };

  Map<String, dynamic> toSupabase() => {
        'id': id,
        'name': name,
        'requested_by': requestedBy,
        'status': status,
        'requested_at': requestedAt.toIso8601String(),
      };

  factory DestinationRequest.fromSupabase(Map<String, dynamic> r) =>
      DestinationRequest(
        id: r['id'] as String,
        name: r['name'] as String,
        requestedBy: r['requested_by'] as String,
        status: r['status'] as String? ?? 'pending',
        requestedAt: DateTime.parse(r['requested_at'] as String),
      );

  factory DestinationRequest.fromJson(Map<String, dynamic> j) =>
      DestinationRequest(
        id: j['id'] as String,
        name: j['name'] as String,
        requestedBy: j['requestedBy'] as String,
        status: j['status'] as String? ?? 'pending',
        requestedAt: j['requestedAt'] != null
            ? DateTime.tryParse(j['requestedAt'] as String) ?? DateTime.now()
            : DateTime.now(),
      );
}

// ─────────────────────────────────────────────
// Formatting helpers
// ─────────────────────────────────────────────

String formatPkr(int amount) {
  if (amount >= 1000000) {
    return 'PKR ${(amount / 1000000).toStringAsFixed(1)}M';
  }
  if (amount >= 1000) {
    final t = amount ~/ 1000;
    final r = amount % 1000;
    return r == 0 ? 'PKR ${t}k' : 'PKR $t,${r.toString().padLeft(3, '0')}';
  }
  return 'PKR $amount';
}

String formatDate(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.year}';

String formatDateShort(DateTime d) =>
    '${d.day}/${d.month}/${d.year}';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
