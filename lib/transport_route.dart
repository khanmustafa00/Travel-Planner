/// Transport routes: a provider defines a route once (start → end with any
/// number of ordered intermediate stops) and travelers can ride it in either
/// direction.
///
/// Stored in a transport listing's `details.routes` as
/// `{from, to, stops: [..], price, basis, duration}`. Routes saved before
/// stops existed simply have no `stops` key and behave as direct routes.
library;

bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

List<String> _cleanStops(Object? raw) => raw is List
    ? raw
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList()
    : <String>[];

/// One route as the provider defined it.
class TransportRoute {
  const TransportRoute({
    required this.from,
    required this.to,
    this.stops = const [],
    this.price = 0,
    this.basis = 'per seat',
    this.duration = '',
  });

  factory TransportRoute.fromJson(Map<dynamic, dynamic> j) => TransportRoute(
        from: (j['from'] as String? ?? '').trim(),
        to: (j['to'] as String? ?? '').trim(),
        stops: _cleanStops(j['stops']),
        price: int.tryParse(j['price']?.toString() ?? '') ?? 0,
        basis: j['basis'] as String? ?? 'per seat',
        duration: j['duration'] as String? ?? '',
      );

  /// Every route of a transport listing's `details`.
  static List<TransportRoute> fromDetails(Map<String, dynamic> details) =>
      (details['routes'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map(TransportRoute.fromJson)
          .toList();

  final String from;
  final String to;

  /// Intermediate stops in travel order from [from] to [to].
  final List<String> stops;
  final int price;
  final String basis;
  final String duration;

  /// Whether [place] is the start, the end or one of the stops.
  bool touches(String place) =>
      _same(from, place) || _same(to, place) || stops.any((s) => _same(s, place));

  /// Whether any endpoint or stop contains [query] (case-insensitive).
  bool mentions(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return false;
    return [from, to, ...stops].any((p) => p.toLowerCase().contains(q));
  }

  /// This route ridden forward or (when [reverse]) backward.
  RouteLeg leg({bool reverse = false}) =>
      RouteLeg(from: from, to: to, stops: stops, reversed: reverse);
}

/// A route as one traveler rides it: the provider's definition plus the
/// direction. Saved with the trip so it renders the same after reload.
class RouteLeg {
  const RouteLeg({
    required this.from,
    required this.to,
    this.stops = const [],
    this.reversed = false,
  });

  /// As defined by the provider (never swapped).
  final String from;
  final String to;
  final List<String> stops;

  /// True when travelling End → Start.
  final bool reversed;

  String get start => reversed ? to : from;
  String get end => reversed ? from : to;

  /// The stops between [start] and [end], in travel order.
  List<String> get stopsInOrder =>
      reversed ? stops.reversed.toList() : List.of(stops);

  /// Start, every stop, end — in the order they are reached.
  List<String> get sequence => [start, ...stopsInOrder, end];

  /// "Start → End" (stops are left out on purpose; see [sequence]).
  String get label => '$start → $end';

  bool get hasStops => stops.isNotEmpty;

  RouteLeg flipped() =>
      RouteLeg(from: from, to: to, stops: stops, reversed: !reversed);

  Map<String, dynamic> toJson() => {
        'from': from,
        'to': to,
        if (stops.isNotEmpty) 'stops': stops,
        if (reversed) 'reversed': true,
      };

  static RouteLeg? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final from = (raw['from'] as String? ?? '').trim();
    final to = (raw['to'] as String? ?? '').trim();
    if (from.isEmpty || to.isEmpty) return null;
    return RouteLeg(
      from: from,
      to: to,
      stops: _cleanStops(raw['stops']),
      reversed: raw['reversed'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RouteLeg &&
      other.from == from &&
      other.to == to &&
      other.reversed == reversed &&
      other.stops.length == stops.length &&
      Iterable.generate(stops.length).every((i) => other.stops[i] == stops[i]);

  @override
  int get hashCode => Object.hash(from, to, reversed, Object.hashAll(stops));
}

/// Which way a traveler heading for [destination] most likely rides
/// [route]. When both ends are trip destinations the trip order decides
/// (earlier destination first). Otherwise the route is ridden *towards*
/// [destination]: reversed only when [destination] is the route's start.
/// Null when the route does not touch [destination] at all.
bool? reverseFor(
  TransportRoute route,
  String destination, {
  List<String> tripDestinations = const [],
}) {
  if (!route.touches(destination)) return null;
  int indexOf(String p) => tripDestinations.indexWhere((d) => _same(d, p));
  final fromIdx = indexOf(route.from);
  final toIdx = indexOf(route.to);
  if (fromIdx >= 0 && toIdx >= 0) return fromIdx > toIdx;
  return _same(route.from, destination);
}

/// Direction for a traveler who boards at [start] and/or gets off at [end]
/// (either may be empty). Places are matched against the route's start,
/// stops and end, ignoring case.
///
/// * Both given: the route must pass both; it is reversed when [start]
///   comes after [end] in the provider's order (Gupis → Gilgit on a route
///   defined Gilgit → … → Gupis).
/// * Only [start]: ride onward from it — reversed when it is the route's
///   end, otherwise forward.
/// * Only [end]: ride towards it — reversed when it is the route's start.
///
/// Null when the route cannot take that trip (or nothing was given).
bool? reverseForTrip(TransportRoute route, {String start = '', String end = ''}) {
  final seq = [route.from, ...route.stops, route.to];
  int indexOf(String p) => seq.indexWhere((s) => _same(s, p));
  final s = start.trim(), e = end.trim();
  final i = s.isEmpty ? -1 : indexOf(s);
  final j = e.isEmpty ? -1 : indexOf(e);
  if (s.isNotEmpty && e.isNotEmpty) {
    if (i < 0 || j < 0 || i == j) return null;
    return i > j;
  }
  if (s.isNotEmpty) return i < 0 ? null : i == seq.length - 1;
  if (e.isNotEmpty) return j < 0 ? null : j == 0;
  return null;
}

/// Route ids are `<listingId>_<start>_<end>`, so the two directions of one
/// route get different ids.
String routeOptionId(String listingId, RouteLeg leg) =>
    '${listingId}_${leg.start}_${leg.end}';

/// A problem with a route a provider entered, or null when it is fine.
/// [routes] is every route of the listing (for the duplicate check).
String? validateRoute(
    TransportRoute route, int index, List<TransportRoute> routes) {
  if (route.from.isEmpty ||
      route.to.isEmpty ||
      _same(route.from, route.to) ||
      route.price <= 0) {
    return 'Complete each route with a valid price';
  }
  final seen = <String>{route.from.toLowerCase(), route.to.toLowerCase()};
  for (final s in route.stops) {
    if (s.isEmpty) return 'Choose a place for every stop on route ${index + 1}';
    if (!seen.add(s.toLowerCase())) {
      return 'Route ${index + 1} visits "$s" twice';
    }
  }
  for (var i = 0; i < index; i++) {
    final other = routes[i];
    final sameWay = _same(other.from, route.from) && _same(other.to, route.to);
    final otherWay = _same(other.from, route.to) && _same(other.to, route.from);
    if (sameWay) return 'Duplicate routes are not allowed';
    if (otherWay) {
      return 'Route ${index + 1} is route ${i + 1} reversed. '
          'Routes work in both directions, so it is not needed.';
    }
  }
  return null;
}
