import 'package:flutter/material.dart';

/// The three kinds of listing a provider can create. `name` is exactly the
/// value stored in `listings.type` (Supabase check constraint).
enum ListingType {
  guesthouse,
  transport,
  restaurant;

  static ListingType? fromName(String? value) {
    for (final t in values) {
      if (t.name == value) return t;
    }
    return null;
  }

  String get label => switch (this) {
        ListingType.guesthouse => 'Guesthouse / Hotel',
        ListingType.transport => 'Transport',
        ListingType.restaurant => 'Restaurant',
      };

  String get shortLabel => switch (this) {
        ListingType.guesthouse => 'Guesthouse',
        ListingType.transport => 'Transport',
        ListingType.restaurant => 'Restaurant',
      };

  String get pickerSubtitle => switch (this) {
        ListingType.guesthouse => 'List rooms for travelers',
        ListingType.transport => 'List jeeps, shared rides or coach service',
        ListingType.restaurant => 'List your restaurant, café or dhaba and its menu',
      };

  IconData get icon => switch (this) {
        ListingType.guesthouse => Icons.hotel_outlined,
        ListingType.transport => Icons.directions_car_outlined,
        ListingType.restaurant => Icons.restaurant_outlined,
      };

  /// Titles of wizard steps 1–4.
  List<String> get stepTitles => switch (this) {
        ListingType.guesthouse => const [
            'Basic info', 'Photos and rooms', 'Pricing', 'Review'],
        ListingType.transport => const [
            'Service details', 'Vehicles', 'Routes and pricing', 'Review'],
        ListingType.restaurant => const [
            'Restaurant details', 'Photos', 'Menu and prices', 'Review'],
      };

  /// `details` keys that belong only to OTHER types. They are dropped before a
  /// listing is saved so, e.g., a restaurant never carries an empty room list.
  Set<String> get foreignDetailKeys => switch (this) {
        ListingType.guesthouse => const {
            'vehicles', 'routes', 'serviceType', 'operatorName',
            'baseLocation', 'menu', 'cuisine', 'priceRange'},
        ListingType.transport => const {
            'rooms', 'seasons', 'menu', 'cuisine', 'priceRange'},
        ListingType.restaurant => const {
            'rooms', 'seasons', 'vehicles', 'routes', 'serviceType',
            'operatorName', 'baseLocation'},
      };
}

/// Restaurant price tiers. The short name is what is stored in
/// `details.priceRange`; [priceRangeLabel] adds the per-person guide.
const List<String> kRestaurantPriceRanges = ['Budget', 'Mid-range', 'Premium'];

const Map<String, String> _priceRangeGuide = {
  'Budget': 'under PKR 1,000 per person',
  'Mid-range': 'PKR 1,000–2,500 per person',
  'Premium': 'over PKR 2,500 per person',
};

/// "Budget — under PKR 1,000 per person". Unknown values are returned as-is.
String priceRangeLabel(String range) {
  final guide = _priceRangeGuide[range];
  return guide == null ? range : '$range — $guide';
}

/// Maps any stored or displayed value to a tier name. Accepts the tier name,
/// its full label, and the old rupee-sign values (₨ / ₨₨ / ₨₨₨) saved by
/// earlier builds. Returns null when it is none of those.
String? normalizePriceRange(String? value) {
  if (value == null) return null;
  final v = value.trim();
  for (final range in kRestaurantPriceRanges) {
    if (v == range || v == priceRangeLabel(range)) return range;
  }
  const legacy = {'₨': 'Budget', '₨₨': 'Mid-range', '₨₨₨': 'Premium'};
  return legacy[v];
}

const List<String> kMenuCategories = [
  'Breakfast', 'Starters', 'Mains', 'BBQ', 'Snacks', 'Desserts', 'Beverages',
];

/// Returns an error message for the first invalid menu item, or null when the
/// menu is ready to submit. Each item: {name, description, price, category}.
String? validateMenuItems(List<Map<String, dynamic>> items) {
  if (items.isEmpty) return 'Add at least one menu item';
  final seen = <String>{};
  for (final item in items) {
    final name = (item['name'] as String? ?? '').trim();
    if (name.isEmpty) return 'Every menu item needs a name';
    final price = (item['price'] as num?)?.toInt() ?? 0;
    if (price <= 0) return 'Every menu item needs a price above 0';
    if (!seen.add(name.toLowerCase())) return 'Duplicate menu item: $name';
  }
  return null;
}
