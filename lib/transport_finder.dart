import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'autocomplete_search_field.dart';
import 'listing_detail_sheet.dart';
import 'listing_photo.dart';
import 'mock_data.dart';

/// Transport tab: Start and Destination typeahead fields. Once a place is
/// picked, lists every route that can make the trip — in either direction,
/// boarding or getting off at intermediate stops — instead of [child]
/// (the normal transport listings).
class TransportFinder extends StatelessWidget {
  const TransportFinder({
    super.key,
    required this.startCtrl,
    required this.endCtrl,
    required this.onChanged,
    required this.chosen,
    required this.onToggle,
    required this.child,
  });

  final TextEditingController startCtrl;
  final TextEditingController endCtrl;

  /// Either field changed (rebuild the results).
  final VoidCallback onChanged;

  /// Rides added to the itinerary, by listing id.
  final Map<String, TransportMatch> chosen;
  final ValueChanged<TransportMatch> onToggle;
  final Widget child;

  /// Every place a traveler can type: destinations plus route stops.
  static List<String> places() {
    final seen = <String>{};
    final out = <String>[];
    void add(String p) {
      if (p.trim().isNotEmpty && seen.add(p.toLowerCase())) out.add(p);
    }

    MockStore.allDestinations.forEach(add);
    for (final l in MockStore.listings) {
      if (l.type != 'transport' || l.status != 'approved') continue;
      for (final r in TransportRoute.fromDetails(l.details)) {
        [r.from, ...r.stops, r.to].forEach(add);
      }
    }
    return out;
  }

  /// [text] as a known place (any case), or null.
  static String? resolve(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return null;
    for (final p in places()) {
      if (p.toLowerCase() == t) return p;
    }
    return null;
  }

  Widget _field(String label, IconData icon, TextEditingController ctrl,
          String fieldKey) =>
      AutocompleteSearchField(
        fieldKey: ValueKey(fieldKey),
        controller: ctrl,
        hint: label,
        icon: icon,
        dense: true,
        suggestions: () => places().map((p) => SearchSuggestion(p, icon: icon)),
        onChanged: (_) => onChanged(),
        onSelected: (_) => onChanged(),
        onCleared: onChanged,
      );

  void _swap() {
    final s = startCtrl.text;
    startCtrl.text = endCtrl.text;
    endCtrl.text = s;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final startText = startCtrl.text.trim();
    final endText = endCtrl.text.trim();
    final start = resolve(startText);
    final end = resolve(endText);
    final searching = startText.isNotEmpty || endText.isNotEmpty;

    Widget body;
    if (!searching) {
      body = child;
    } else if ((startText.isNotEmpty && start == null) ||
        (endText.isNotEmpty && end == null)) {
      body = const _Message(
        icon: Icons.touch_app_outlined,
        text: 'Pick a place from the suggestions to see matching routes.',
      );
    } else {
      final matches =
          MockStore.routeMatches(start: start ?? '', end: end ?? '');
      body = matches.isEmpty
          ? _Message(
              icon: Icons.search_off_rounded,
              text: start != null && end != null
                  ? 'No transport goes from $start to $end yet.'
                  : 'No transport ${start != null ? 'leaves from $start' : 'goes to $end'} yet.',
            )
          : ListView.builder(
              key: const ValueKey('ride_results'),
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
              itemCount: matches.length,
              itemBuilder: (context, i) {
                final m = matches[i];
                final picked = chosen[m.listing.id];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _RideCard(
                    match: m,
                    board: start,
                    alight: end,
                    selected: picked != null && picked.leg == m.leg,
                    onToggle: () => onToggle(m),
                  ),
                );
              },
            );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    _field('Start', Icons.trip_origin, startCtrl, 'ride_start'),
                    const SizedBox(height: 8),
                    _field('Destination', Icons.location_on_outlined, endCtrl,
                        'ride_end'),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('ride_swap'),
                tooltip: 'Swap start and destination',
                onPressed: _swap,
                icon: const Icon(Icons.swap_vert_rounded,
                    color: AppColors.summitGold),
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.textFaint, size: 44),
              const SizedBox(height: 14),
              Text(text, style: AppTheme.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

/// One route that fits the search: only Start → End of the active
/// direction; tap for the full stop-by-stop timeline.
class _RideCard extends StatelessWidget {
  const _RideCard({
    required this.match,
    required this.board,
    required this.alight,
    required this.selected,
    required this.onToggle,
  });

  final TransportMatch match;
  final String? board;
  final String? alight;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final leg = match.leg;
    final r = match.route;
    final n = r.stops.length;
    final facts = [
      if (n > 0) '$n stop${n == 1 ? '' : 's'}' else 'Direct',
      if (r.duration.isNotEmpty) '~${r.duration}',
      'PKR ${r.price}/${r.basis}',
    ].join(' · ');
    final partial =
        (board != null && board!.toLowerCase() != leg.start.toLowerCase()) ||
            (alight != null && alight!.toLowerCase() != leg.end.toLowerCase());

    return Material(
      color: AppColors.glassFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.summitGold : AppColors.glassBorder,
          width: selected ? 1.8 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('ride_${match.listing.id}_${leg.start}_${leg.end}'),
        onTap: () => ListingDetailSheet.show(context, match.listing,
            route: leg, isInTrip: selected, onAddToTrip: () {
          Navigator.of(context).pop();
          onToggle();
        }, onRemoveFromTrip: () {
          Navigator.of(context).pop();
          onToggle();
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(
                    key: const ValueKey('ride_photo'),
                    url: match.listing.imageUrl,
                    icon: Icons.directions_car_outlined,
                    color:
                        MockStore.destinationColor(match.listing.destination),
                    iconSize: 40,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.5, 1.0],
                        colors: [Colors.transparent, Color(0xAA000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('Transport',
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
            _details(facts, partial, leg),
          ],
        ),
      ),
    );
  }

  Widget _details(String facts, bool partial, RouteLeg leg) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            const Icon(Icons.directions_car_outlined,
                color: AppColors.summitGold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(match.listing.businessName,
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textMuted)),
                  const SizedBox(height: 2),
                  Text(leg.label,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(facts,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textFaint)),
                  if (partial)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'Board at ${board ?? leg.start} · get off at ${alight ?? leg.end}',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.summitGold),
                      ),
                    ),
                  const Text('Tap for every stop',
                      style: TextStyle(
                          fontSize: 11.5, color: AppColors.textFaint)),
                ],
              ),
            ),
            IconButton(
              tooltip: selected ? 'Remove from trip' : 'Add to trip',
              onPressed: onToggle,
              icon: Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                color: AppColors.summitGold,
              ),
            ),
          ],
        ),
      );
}
