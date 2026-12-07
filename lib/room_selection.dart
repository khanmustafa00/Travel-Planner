/// Hotel / guesthouse room choices: what a listing offers ([RoomOffer]) and
/// what a traveler picked ([RoomSelection]), plus the cost maths.
library;

/// One room type a guesthouse offers, read from `details['rooms']`.
class RoomOffer {
  const RoomOffer({
    required this.type,
    required this.offSeasonRate,
    required this.peakRate,
    required this.available,
    required this.capacity,
  });

  final String type;
  final int offSeasonRate;
  final int peakRate;

  /// How many rooms of this type the property has.
  final int available;

  /// Guests per room.
  final int capacity;

  /// Per-night rate for a stay starting on a peak or off-season date.
  int rateFor({required bool peak}) =>
      peak && peakRate > 0 ? peakRate : offSeasonRate;

  static int _int(Object? v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString().trim() ?? '') ?? 0;

  /// Room types with a usable price, in the order the provider listed them.
  static List<RoomOffer> fromDetails(Map<String, dynamic> details) {
    final raw = details['rooms'];
    if (raw is! List) return const [];
    final offers = <RoomOffer>[];
    for (final r in raw.whereType<Map>()) {
      final type = (r['type'] as String? ?? '').trim();
      final off = _int(r['offSeason']);
      if (type.isEmpty || off <= 0) continue;
      offers.add(RoomOffer(
        type: type,
        offSeasonRate: off,
        peakRate: _int(r['peak']),
        available: _int(r['rooms']).clamp(1, 999),
        capacity: _int(r['capacity']).clamp(1, 99),
      ));
    }
    return offers;
  }

  /// True when [date] falls inside one of the listing's peak periods
  /// (`details['seasons']`: `[{name, start, end}]`, ISO dates).
  static bool isPeak(Map<String, dynamic> details, DateTime date) {
    final raw = details['seasons'];
    if (raw is! List) return false;
    final day = DateTime(date.year, date.month, date.day);
    for (final s in raw.whereType<Map>()) {
      final start = DateTime.tryParse(s['start']?.toString() ?? '');
      final end = DateTime.tryParse(s['end']?.toString() ?? '');
      if (start == null || end == null) continue;
      final from = DateTime(start.year, start.month, start.day);
      final to = DateTime(end.year, end.month, end.day);
      if (!day.isBefore(from) && !day.isAfter(to)) return true;
    }
    return false;
  }
}

/// Rooms of one type a traveler chose. Saved inside the itinerary item.
class RoomSelection {
  const RoomSelection({
    required this.type,
    required this.count,
    required this.ratePerNight,
    this.capacity = 1,
  });

  final String type;
  final int count;
  final int ratePerNight;
  final int capacity;

  /// `Room Type × Quantity × Nights`.
  int subtotal(int nights) => count * ratePerNight * nights;

  RoomSelection withCount(int value) => RoomSelection(
      type: type, count: value, ratePerNight: ratePerNight, capacity: capacity);

  Map<String, dynamic> toJson() => {
        'type': type,
        'count': count,
        'ratePerNight': ratePerNight,
        'capacity': capacity,
      };

  factory RoomSelection.fromJson(Map<String, dynamic> j) => RoomSelection(
        type: j['type'] as String? ?? '',
        count: (j['count'] as num?)?.toInt() ?? 0,
        ratePerNight: (j['ratePerNight'] as num?)?.toInt() ?? 0,
        capacity: (j['capacity'] as num?)?.toInt() ?? 1,
      );

  static List<RoomSelection> listFromJson(Object? raw) => raw is List
      ? raw
          .whereType<Map>()
          .map((m) => RoomSelection.fromJson(Map<String, dynamic>.from(m)))
          .where((r) => r.count > 0)
          .toList()
      : const [];

  @override
  bool operator ==(Object other) =>
      other is RoomSelection &&
      other.type == type &&
      other.count == count &&
      other.ratePerNight == ratePerNight &&
      other.capacity == capacity;

  @override
  int get hashCode => Object.hash(type, count, ratePerNight, capacity);
}

/// Total stay cost for [rooms] over [nights].
int roomsTotal(List<RoomSelection> rooms, int nights) =>
    rooms.fold(0, (sum, r) => sum + r.subtotal(nights));

/// Guests the chosen rooms can sleep.
int roomsCapacity(List<RoomSelection> rooms) =>
    rooms.fold(0, (sum, r) => sum + r.count * r.capacity);

/// "2× Double, 1× Family · 3 nights". Empty when nothing is chosen.
String roomSummary(List<RoomSelection> rooms, int nights) {
  final chosen = rooms.where((r) => r.count > 0).toList();
  if (chosen.isEmpty) return '';
  final parts = chosen.map((r) => '${r.count}× ${r.type}').join(', ');
  return nights > 0
      ? '$parts · $nights ${nights == 1 ? 'night' : 'nights'}'
      : parts;
}

/// A sensible starting choice: the cheapest room type, enough rooms to sleep
/// [groupSize] (as far as that type's availability allows).
List<RoomSelection> defaultRoomSelection(
  List<RoomOffer> offers,
  int groupSize, {
  bool peak = false,
}) {
  if (offers.isEmpty) return const [];
  final cheapest = offers.reduce(
      (a, b) => a.rateFor(peak: peak) <= b.rateFor(peak: peak) ? a : b);
  final needed = (groupSize.clamp(1, 999) / cheapest.capacity).ceil();
  return [
    RoomSelection(
      type: cheapest.type,
      count: needed.clamp(1, cheapest.available),
      ratePerNight: cheapest.rateFor(peak: peak),
      capacity: cheapest.capacity,
    ),
  ];
}
