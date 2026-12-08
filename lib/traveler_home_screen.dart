import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';
import 'auth_landing_screen.dart';
import 'autocomplete_search_field.dart';
import 'customer_support_screen.dart';
import 'glass_card.dart';
import 'itinerary_screen.dart';
import 'listing_photo.dart';
import 'listing_detail_sheet.dart';
import 'listing_type.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'provider_listing_screen.dart';
import 'route_timeline.dart';
import 'transport_finder.dart';
import 'suggestions_screen.dart';
import 'trip_plan_screen.dart';
import 'explore_walkthrough.dart';
import 'onboarding_controller.dart';

/// Root shell for all post-login traveler screens.
class TravelerHomeScreen extends StatefulWidget {
  const TravelerHomeScreen({super.key, this.name = ''});

  final String name;

  @override
  State<TravelerHomeScreen> createState() => _TravelerHomeScreenState();
}

class _TravelerHomeScreenState extends State<TravelerHomeScreen> {
  int _tab = 0;

  // Bottom-nav walkthrough keys
  final GlobalKey _navExploreKey = GlobalKey();
  final GlobalKey _navTripsKey = GlobalKey();
  final GlobalKey _navAccountKey = GlobalKey();
  final GlobalKey _navSupportKey = GlobalKey();

  // Replay trigger: incrementing fires the walkthrough on _ExploreTabState
  final _replayTrigger = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    MockStore.loadSavedItineraries().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _replayTrigger.dispose();
    super.dispose();
  }

  Future<void> _replayTour() async {
    // Replay only re-runs the walkthrough (force: true). Quick Tips stays
    // marked as seen, so it does not pop up again on the next launch.
    if (!mounted) return;
    setState(() => _tab = 0);
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _replayTrigger.value++;
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _ExploreTab(
        name: widget.name,
        onRefresh: () => setState(() {}),
        navExploreKey: _navExploreKey,
        navTripsKey: _navTripsKey,
        navAccountKey: _navAccountKey,
        navSupportKey: _navSupportKey,
        replayTrigger: _replayTrigger,
      ),
      _TripsTab(onRefresh: () => setState(() {})),
      _AccountTab(name: widget.name, onReplayTour: _replayTour),
      CustomerSupportTab(
        initialName: widget.name,
        initialEmail: SupportService.signedInEmail ?? '',
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: BackdropLayer()),
          IndexedStack(index: _tab, children: pages),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.midnight.withAlpha(230),
        indicatorColor: AppColors.summitGold,
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: KeyedSubtree(
                key: _navExploreKey, child: const Icon(Icons.explore_outlined)),
            selectedIcon: const Icon(Icons.explore_rounded),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: KeyedSubtree(
                key: _navTripsKey, child: const Icon(Icons.map_outlined)),
            selectedIcon: const Icon(Icons.map_rounded),
            label: 'My Trips',
          ),
          NavigationDestination(
            icon: KeyedSubtree(
                key: _navAccountKey,
                child: const Icon(Icons.person_outline_rounded)),
            selectedIcon: const Icon(Icons.person_rounded),
            label: 'Account',
          ),
          NavigationDestination(
            icon: KeyedSubtree(
                key: _navSupportKey,
                child: const Icon(Icons.headset_mic_outlined)),
            selectedIcon: const Icon(Icons.headset_mic_rounded),
            label: 'Support',
            tooltip: 'Customer Support',
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Explore tab — filter header + Stays / Transport / Food tabs
// ─────────────────────────────────────────────────────────────────────────────

class _ExploreTab extends StatefulWidget {
  const _ExploreTab({
    required this.name,
    required this.onRefresh,
    required this.navExploreKey,
    required this.navTripsKey,
    required this.navAccountKey,
    required this.navSupportKey,
    required this.replayTrigger,
  });

  final String name;
  final VoidCallback onRefresh;
  final GlobalKey navExploreKey;
  final GlobalKey navTripsKey;
  final GlobalKey navAccountKey;
  final GlobalKey navSupportKey;
  final ValueNotifier<int> replayTrigger;

  @override
  State<_ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<_ExploreTab>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Filter state
  String _searchQuery = '';
  final Set<String> _selectedDests = {};
  DateTime? _startDate;
  DateTime? _endDate;
  int _groupSize = 2;
  int _maxBudget = 0;
  bool _filterExpanded = false;

  // Selected items for itinerary building
  final Set<String> _selectedIds = {};

  // Transport tab Start / Destination search, and the rides (route +
  // direction) picked from it, by listing id.
  final _rideStartCtrl = TextEditingController();
  final _rideEndCtrl = TextEditingController();
  final Map<String, TransportMatch> _chosenRides = {};

  void _toggleRide(TransportMatch m) {
    setState(() {
      final id = m.listing.id;
      if (_chosenRides[id]?.leg == m.leg) {
        _chosenRides.remove(id);
        _selectedIds.remove(id);
      } else {
        _chosenRides[id] = m;
        _selectedIds.add(id);
      }
    });
  }

  // Walkthrough keys
  final GlobalKey _filterBtnKey = GlobalKey();
  final GlobalKey _searchFieldKey = GlobalKey();
  final GlobalKey _destChipsKey = GlobalKey();
  final GlobalKey _tabBarKey = GlobalKey();
  final GlobalKey _closuresBannerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _tabCtrl.addListener(() => setState(() {}));
    widget.replayTrigger.addListener(_onReplayTriggered);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runFirstTimeTours();
    });
  }

  void _onReplayTriggered() {
    _runFirstTimeTours(force: true);
  }

  @override
  void dispose() {
    widget.replayTrigger.removeListener(_onReplayTriggered);
    _tabCtrl.dispose();
    _rideStartCtrl.dispose();
    _rideEndCtrl.dispose();
    super.dispose();
  }

  Future<void> _runFirstTimeTours({bool force = false}) {
    if (!mounted) return Future.value();
    return OnboardingController.run(
      context,
      force: force,
      walkthrough: (force) => showExploreWalkthroughIfNeeded(
        context,
        filterBtnKey: _filterBtnKey,
        searchFieldKey: _searchFieldKey,
        tabBarKey: _tabBarKey,
        destChipsKey: _destChipsKey,
        closuresBannerKey: _closuresBannerKey,
        navExploreKey: widget.navExploreKey,
        navTripsKey: widget.navTripsKey,
        navAccountKey: widget.navAccountKey,
        navSupportKey: widget.navSupportKey,
        force: force,
      ),
    );
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  List<MockListing> _filtered(String type) {
    return MockStore.listings.where((l) {
      if (l.status != 'approved') return false;
      if (l.type != type) return false;
      // Transport routes run both ways: a route touching a selected
      // destination (start, end or stop) counts, not only the base.
      final routes = l.type == 'transport'
          ? TransportRoute.fromDetails(l.details)
          : const <TransportRoute>[];
      if (_selectedDests.isNotEmpty &&
          !_selectedDests.contains(l.destination) &&
          !routes.any((r) => _selectedDests.any(r.touches))) {
        return false;
      }
      final q = _searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        if (!l.businessName.toLowerCase().contains(q) &&
            !l.destination.toLowerCase().contains(q) &&
            !routes.any((r) => r.mentions(q))) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  /// Everything the Explore search can suggest: destinations, approved
  /// listings and places on transport routes.
  Iterable<SearchSuggestion> _searchSuggestions() sync* {
    final approved =
        MockStore.listings.where((l) => l.status == 'approved').toList();
    for (final d in MockStore.allDestinations) {
      yield SearchSuggestion(d, subtitle: 'Destination');
    }
    for (final l in approved) {
      yield SearchSuggestion(
        l.businessName,
        subtitle: '${ListingType.fromName(l.type)?.label ?? 'Listing'} · '
            '${l.destination}',
        icon: l.icon,
      );
    }
    for (final l in approved.where((l) => l.type == 'transport')) {
      for (final r in TransportRoute.fromDetails(l.details)) {
        for (final p in [r.from, ...r.stops, r.to]) {
          yield SearchSuggestion(p, subtitle: 'Destination');
        }
      }
    }
  }

  void _toggleDest(String dest) {
    setState(() {
      if (_selectedDests.contains(dest)) {
        _selectedDests.remove(dest);
      } else if (_selectedDests.length < 3) {
        _selectedDests.add(dest);
      }
    });
  }

  void _getSuggestions() {
    if (_selectedDests.isEmpty) return;
    final req = TripRequirements(
      destinations: _selectedDests.toList(),
      startDate: _startDate ?? DateTime.now().add(const Duration(days: 7)),
      endDate: _endDate ??
          DateTime.now().add(Duration(days: 7 + _selectedDests.length * 2)),
      groupSize: _groupSize,
      budgetPkr: _maxBudget > 0 ? _maxBudget : 50000,
    );
    Navigator.of(context).push<void>(
      SmoothPageRoute(builder: (_) => SuggestionsScreen(requirements: req)),
    );
  }

  Future<void> _pickStart() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      initialDate: _startDate ?? DateTime.now().add(const Duration(days: 7)),
      builder: _datepickerTheme,
    );
    if (date != null && mounted) {
      setState(() {
        _startDate = date;
        if (_endDate != null && !_endDate!.isAfter(date)) _endDate = null;
      });
    }
  }

  Future<void> _pickEnd() async {
    final firstDate =
        _startDate?.add(const Duration(days: 1)) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 60)),
      initialDate: _endDate ?? firstDate.add(const Duration(days: 5)),
      builder: _datepickerTheme,
    );
    if (date != null && mounted) setState(() => _endDate = date);
  }

  Widget _datepickerTheme(BuildContext context, Widget? child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.summitGold,
            onPrimary: AppColors.deepNight,
            surface: AppColors.midnight,
            onSurface: AppColors.textOnDark,
          ),
        ),
        child: child!,
      );

  void _buildItinerary() {
    if (_selectedIds.isEmpty) return;
    final selected = MockStore.listings
        .where((l) => _selectedIds.contains(l.id))
        .toList();

    final destinations = {
      ..._selectedDests,
      ...selected
          .where((l) => !_chosenRides.containsKey(l.id))
          .map((l) => l.destination),
      // A ride picked in the Transport search goes where the traveler goes.
      for (final l in selected)
        if (_chosenRides[l.id] case final ride?) ride.leg.end,
    }.toList();
    final req = TripRequirements(
      destinations: destinations,
      startDate: _startDate ?? DateTime.now().add(const Duration(days: 7)),
      endDate: _endDate ??
          DateTime.now().add(Duration(days: 7 + destinations.length * 2)),
      groupSize: _groupSize,
      budgetPkr: _maxBudget > 0 ? _maxBudget : 50000,
    );

    // Convert listings to SuggestionOptions. Hotels get one option holding
    // their room choice (cheapest room type, enough rooms for the group).
    final options = selected.map((l) {
      if (l.isGuesthouse) {
        final hotel = MockStore.hotelOption(l,
            destination: l.destination,
            nights: req.nightsPerDest,
            groupSize: req.groupSize,
            startDate: req.startDate);
        if (hotel != null) return hotel;
      }
      final picked = _chosenRides[l.id];
      if (picked != null) {
        final ride = MockStore.transportOption(l, picked.route,
            reverse: picked.leg.reversed,
            destination: picked.leg.end,
            groupSize: req.groupSize);
        if (ride != null) return ride;
      }
      if (l.type == 'transport') {
        final ride = _transportFromExplore(l, req);
        if (ride != null) return ride;
      }
      return SuggestionOption(
        id: l.id,
        type: l.isGuesthouse
            ? 'accommodation'
            : l.isRestaurant
                ? 'food'
                : 'transport',
        destination: l.destination,
        title: l.businessName,
        description: l.details['description'] as String? ?? '',
        basePrice: l.isGuesthouse
            ? _extractBasePrice(l)
            : l.isRestaurant
                ? _extractMenuBasePrice(l)
                : _extractRouteBasePrice(l),
        priceLabel: '',
        calculatedTotal: _calcListingTotal(l, req),
        icon: l.icon,
        listingId: l.id,
        photoUrl: l.imageUrl,
      );
    }).toList();

    Navigator.of(context).push<void>(
      SmoothPageRoute(
        builder: (_) => ItineraryScreen(requirements: req, selectedOptions: options),
      ),
    );
  }

  /// A transport listing picked on Explore: its first route that touches a
  /// trip destination (or simply its first route), ridden in the direction
  /// the trip goes.
  SuggestionOption? _transportFromExplore(MockListing l, TripRequirements req) {
    final routes = TransportRoute.fromDetails(l.details)
        .where((r) => r.price > 0)
        .toList();
    if (routes.isEmpty) return null;
    for (final dest in req.destinations) {
      for (final r in routes) {
        final reverse =
            reverseFor(r, dest, tripDestinations: req.destinations);
        if (reverse != null) {
          return MockStore.transportOption(l, r,
              reverse: reverse, destination: dest, groupSize: req.groupSize);
        }
      }
    }
    return MockStore.transportOption(l, routes.first,
        reverse: false, destination: l.destination, groupSize: req.groupSize);
  }

  int _extractBasePrice(MockListing l) {
    final rooms = l.details['rooms'] as List<dynamic>? ?? [];
    if (rooms.isEmpty) return 0;
    return int.tryParse(rooms.first['offSeason']?.toString() ?? '') ?? 0;
  }

  int _extractMenuBasePrice(MockListing l) => l.pricePerPerson;

  String _emptyMessage(String type, String noun) {
    final anyApproved = MockStore.listings
        .any((l) => l.type == type && l.status == 'approved');
    if (!anyApproved) return 'No $noun listed yet.\nCheck back soon.';
    return 'No $noun match your search or selected destinations.';
  }

  int _extractRouteBasePrice(MockListing l) {
    final routes = l.details['routes'] as List<dynamic>? ?? [];
    if (routes.isEmpty) return 0;
    return int.tryParse(routes.first['price']?.toString() ?? '') ?? 0;
  }

  int _calcListingTotal(MockListing l, TripRequirements req) {
    if (l.isGuesthouse) {
      final rooms = l.details['rooms'] as List<dynamic>? ?? [];
      if (rooms.isEmpty) return 0;
      final cap = (rooms.first['capacity'] as num?)?.toInt() ?? 2;
      final price = int.tryParse(rooms.first['offSeason']?.toString() ?? '') ?? 0;
      final roomCount = (req.groupSize / cap).ceil();
      return price * roomCount * req.nightsPerDest;
    } else if (l.isRestaurant) {
      return _extractMenuBasePrice(l) * req.groupSize;
    } else {
      final routes = l.details['routes'] as List<dynamic>? ?? [];
      final vehicles = l.details['vehicles'] as List<dynamic>? ?? [];
      final vehicleCap =
          vehicles.isNotEmpty ? (vehicles.first['capacity'] as num?)?.toInt() ?? 5 : 5;
      if (routes.isEmpty) return 0;
      final route = routes.first;
      final price = int.tryParse(route['price']?.toString() ?? '') ?? 0;
      final basis = route['basis'] as String? ?? 'per seat';
      if (basis == 'per vehicle') {
        final trips = (req.groupSize / vehicleCap).ceil();
        return price * (trips < 1 ? 1 : trips);
      }
      return price * req.groupSize;
    }
  }

  @override
  Widget build(BuildContext context) {
    final allClosures = MockStore.closures
        .where((c) => c.isActive || c.isUpcoming)
        .toList();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // ── Top header + filter ──────────────────────────────
          _ExploreHeader(
            greeting: _greeting,
            name: widget.name,
            searchQuery: _searchQuery,
            selectedDests: _selectedDests,
            startDate: _startDate,
            endDate: _endDate,
            groupSize: _groupSize,
            maxBudget: _maxBudget,
            filterExpanded: _filterExpanded,
            closures: allClosures,
            onSearchChanged: (q) => setState(() => _searchQuery = q),
            onDestToggled: _toggleDest,
            onPickStart: _pickStart,
            onPickEnd: _pickEnd,
            onGroupChanged: (v) => setState(() => _groupSize = v),
            onBudgetChanged: (v) => setState(() => _maxBudget = v),
            onToggleFilter: () =>
                setState(() => _filterExpanded = !_filterExpanded),
            searchSuggestions: _searchSuggestions,
            onGetSuggestions: _selectedDests.isNotEmpty ? _getSuggestions : null,
            filterBtnKey: _filterBtnKey,
            searchFieldKey: _searchFieldKey,
            destChipsKey: _destChipsKey,
            closuresBannerKey: _closuresBannerKey,
          ),

          // ── Tab bar ──────────────────────────────────────────
          Container(
            color: Colors.transparent,
            child: TabBar(
              key: _tabBarKey,
              controller: _tabCtrl,
              indicatorColor: AppColors.summitGold,
              indicatorWeight: 2.5,
              labelColor: AppColors.summitGold,
              unselectedLabelColor: AppColors.textMuted,
              labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 13.5),
              tabs: const [
                Tab(text: 'Stays'),
                Tab(text: 'Transport'),
                Tab(text: 'Food'),
              ],
            ),
          ),

          // ── Listing content ──────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _ListingList(
                  listings: _filtered('guesthouse'),
                  selectedIds: _selectedIds,
                  emptyMessage: _emptyMessage('guesthouse', 'stays'),
                  onToggle: (id) =>
                      setState(() => _selectedIds.contains(id)
                          ? _selectedIds.remove(id)
                          : _selectedIds.add(id)),
                ),
                TransportFinder(
                  startCtrl: _rideStartCtrl,
                  endCtrl: _rideEndCtrl,
                  onChanged: () => setState(() {}),
                  chosen: _chosenRides,
                  onToggle: _toggleRide,
                  child: _ListingList(
                    listings: _filtered('transport'),
                    selectedIds: _selectedIds,
                    emptyMessage:
                        _emptyMessage('transport', 'transport services'),
                    onToggle: (id) => setState(() {
                      _chosenRides.remove(id);
                      _selectedIds.contains(id)
                          ? _selectedIds.remove(id)
                          : _selectedIds.add(id);
                    }),
                  ),
                ),
                _ListingList(
                  listings: _filtered('restaurant'),
                  selectedIds: _selectedIds,
                  emptyMessage: _emptyMessage('restaurant', 'restaurants'),
                  onToggle: (id) =>
                      setState(() => _selectedIds.contains(id)
                          ? _selectedIds.remove(id)
                          : _selectedIds.add(id)),
                ),
              ],
            ),
          ),

          // ── Build itinerary floating bar ─────────────────────
          if (_selectedIds.isNotEmpty)
            _BuildItineraryBar(
              count: _selectedIds.length,
              onTap: _buildItinerary,
              onClear: () => setState(() {
                _selectedIds.clear();
                _chosenRides.clear();
              }),
            ),
        ],
      ),
    );
  }
}

// ── Filter header widget ─────────────────────────────────────────────────────

class _ExploreHeader extends StatelessWidget {
  const _ExploreHeader({
    required this.greeting,
    required this.name,
    required this.searchQuery,
    required this.selectedDests,
    required this.startDate,
    required this.endDate,
    required this.groupSize,
    required this.maxBudget,
    required this.filterExpanded,
    required this.closures,
    required this.onSearchChanged,
    required this.onDestToggled,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onGroupChanged,
    required this.onBudgetChanged,
    required this.onToggleFilter,
    required this.searchSuggestions,
    this.onGetSuggestions,
    this.filterBtnKey,
    this.searchFieldKey,
    this.destChipsKey,
    this.closuresBannerKey,
  });

  final String greeting;
  final String name;
  final String searchQuery;
  final Set<String> selectedDests;
  final DateTime? startDate;
  final DateTime? endDate;
  final int groupSize;
  final int maxBudget;
  final bool filterExpanded;
  final List<RouteClosure> closures;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onDestToggled;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final ValueChanged<int> onGroupChanged;
  final ValueChanged<int> onBudgetChanged;
  final VoidCallback onToggleFilter;
  final Iterable<SearchSuggestion> Function() searchSuggestions;
  final VoidCallback? onGetSuggestions;
  final GlobalKey? filterBtnKey;
  final GlobalKey? searchFieldKey;
  final GlobalKey? destChipsKey;
  final GlobalKey? closuresBannerKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.deepNight.withAlpha(180),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$greeting${name.isNotEmpty ? ', ${name.split(' ').first}' : ''}',
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textOnDark),
                      ),
                      const Text(
                        'Explore Northern Pakistan',
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Container(
                  key: filterBtnKey,
                  child: IconButton(
                    onPressed: onToggleFilter,
                    icon: Icon(
                      filterExpanded
                          ? Icons.tune_rounded
                          : Icons.tune_outlined,
                      color: filterExpanded
                          ? AppColors.summitGold
                          : AppColors.textMuted,
                    ),
                    tooltip: 'Filters',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Closures banner
          if (closures.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: GestureDetector(
                onTap: () => _showClosures(context, closures),
                child: Container(
                  key: closuresBannerKey,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0x1AE9A82C),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x55E9A82C)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          size: 16, color: Color(0xFFE9A82C)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${closures.length} route closure${closures.length > 1 ? 's' : ''} in effect — tap to view',
                          style: const TextStyle(
                              fontSize: 12.5, color: Color(0xFFE9A82C)),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          size: 16, color: Color(0xFFE9A82C)),
                    ],
                  ),
                ),
              ),
            ),

          // Search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: KeyedSubtree(
              key: searchFieldKey,
              child: AutocompleteSearchField(
                fieldKey: const ValueKey('explore_search'),
                hint: 'Search destinations, hotels, transport, food…',
                suggestions: searchSuggestions,
                onChanged: onSearchChanged,
                onSelected: (s) => onSearchChanged(s.label),
                dense: true,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Destination chips — scrollable row (multi-select, max 3)
          SizedBox(
            key: destChipsKey,
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: MockStore.allDestinations.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final dest = MockStore.allDestinations[i];
                final selected = selectedDests.contains(dest);
                final disabled = !selected && selectedDests.length >= 3;
                return FilterChip(
                  selected: selected,
                  onSelected: disabled ? null : (_) => onDestToggled(dest),
                  label: Text(dest),
                  backgroundColor: AppColors.glassFill,
                  selectedColor: AppColors.summitGold,
                  disabledColor: AppColors.glassFill.withAlpha(100),
                  checkmarkColor: AppColors.deepNight,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    color: disabled
                        ? AppColors.textFaint
                        : selected
                            ? AppColors.deepNight
                            : AppColors.textOnDark,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: selected
                        ? AppColors.summitGold
                        : AppColors.glassBorder,
                  ),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Count badge + Get Suggestions button
          if (selectedDests.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.summitGold.withAlpha(30),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: AppColors.summitGold.withAlpha(100)),
                    ),
                    child: Text(
                      '${selectedDests.length}/3 destinations',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.summitGold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (onGetSuggestions != null)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onGetSuggestions,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Get Itinerary'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.summitGold,
                          foregroundColor: AppColors.deepNight,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          textStyle: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 6),

          // Expandable filter panel
          if (filterExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: GlassCard(
                strong: true,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    // Dates row
                    Row(
                      children: [
                        Expanded(
                          child: _DateButton(
                            label: 'Check-in',
                            date: startDate,
                            icon: Icons.flight_takeoff_rounded,
                            onTap: onPickStart,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DateButton(
                            label: 'Check-out',
                            date: endDate,
                            icon: Icons.flight_land_rounded,
                            onTap: onPickEnd,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Group size + budget row
                    Row(
                      children: [
                        Expanded(
                          child: _SmallStepper(
                            label: 'People',
                            icon: Icons.group_outlined,
                            value: groupSize,
                            min: 1,
                            max: 20,
                            onChanged: onGroupChanged,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SmallStepper(
                            label: 'Budget (k PKR)',
                            icon: Icons.payments_outlined,
                            value: maxBudget ~/ 1000,
                            min: 0,
                            max: 500,
                            step: 10,
                            onChanged: (v) => onBudgetChanged(v * 1000),
                            formatValue: (v) => v == 0 ? 'Any' : '${v}k',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static void _showClosures(BuildContext context, List<RouteClosure> closures) {
    String fmt(DateTime d) =>
        '${d.day} ${const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.month - 1]} ${d.year}';

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        expand: false,
        builder: (_, ctrl) => Container(
          decoration: const BoxDecoration(
            color: AppColors.midnight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 4),
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFE9A82C), size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'Route Closures (${closures.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.textOnDark),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.glassBorder),
              Expanded(
                child: ListView.separated(
                  controller: ctrl,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: closures.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = closures[i];
                    final active = c.isActive;
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0x1AE9A82C)
                            : AppColors.glassFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active
                              ? const Color(0x55E9A82C)
                              : AppColors.glassBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.route,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppColors.textOnDark),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: active
                                      ? const Color(0x33FF5252)
                                      : const Color(0x33E9A82C),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  active ? 'Active' : 'Upcoming',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: active
                                          ? const Color(0xFFFF5252)
                                          : const Color(0xFFE9A82C)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.place_outlined,
                                  size: 13, color: AppColors.textFaint),
                              const SizedBox(width: 4),
                              Text(c.destination,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textFaint)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_outlined,
                                  size: 13, color: AppColors.textFaint),
                              const SizedBox(width: 4),
                              Text(
                                '${fmt(c.start)} – ${fmt(c.end)}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textFaint),
                              ),
                            ],
                          ),
                          if (c.reason.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              c.reason,
                              style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                  height: 1.5),
                            ),
                          ],
                          if (c.mapUrl != null && c.mapUrl!.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final uri = Uri.parse(c.mapUrl!.trim());
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri,
                                      mode: LaunchMode.externalApplication);
                                }
                              },
                              icon: const Icon(Icons.map_outlined, size: 14),
                              label: const Text('Open in Maps',
                                  style: TextStyle(fontSize: 12)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    const Color(0xFFE9A82C),
                                side: const BorderSide(
                                    color: Color(0xFFE9A82C)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Listing list ─────────────────────────────────────────────────────────────

class _ListingList extends StatelessWidget {
  const _ListingList({
    required this.listings,
    required this.selectedIds,
    required this.emptyMessage,
    required this.onToggle,
  });

  final List<MockListing> listings;
  final Set<String> selectedIds;
  final String emptyMessage;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded,
                  color: AppColors.textFaint, size: 44),
              const SizedBox(height: 14),
              Text(emptyMessage,
                  style: AppTheme.body,
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      itemCount: listings.length,
      itemBuilder: (ctx, i) {
        final l = listings[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _ListingCard(
            listing: l,
            isSelected: selectedIds.contains(l.id),
            onToggle: () => onToggle(l.id),
          ),
        );
      },
    );
  }
}

// ── Listing card ─────────────────────────────────────────────────────────────

class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.listing,
    required this.isSelected,
    required this.onToggle,
  });

  final MockListing listing;
  final bool isSelected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final dest = listing.destination;
    final color = MockStore.destinationColor(dest);

    return GestureDetector(
      onTap: () => ListingDetailSheet.show(
        context,
        listing,
        isInTrip: isSelected,
        onAddToTrip: onToggle,
        onRemoveFromTrip: onToggle,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.summitGold : AppColors.glassBorder,
            width: isSelected ? 2 : 1,
          ),
          color: AppColors.glassFill,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top: photo ───────────────────────────────────────
            SizedBox(
              height: 185,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(
                      url: listing.imageUrl,
                      icon: listing.icon,
                      color: color,
                      iconSize: 54),
                  // gradient bottom fade for readability
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withAlpha(160)],
                          stops: const [0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                  // destination badge top-left
                  Positioned(
                    top: 10, left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(dest,
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  // bookmark icon top-right
                  Positioned(
                    top: 8, right: 8,
                    child: GestureDetector(
                      onTap: onToggle,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: const BoxDecoration(
                            color: Colors.black38, shape: BoxShape.circle),
                        child: Icon(
                          isSelected ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                          size: 18,
                          color: isSelected ? AppColors.summitGold : Colors.white,
                        ),
                      ),
                    ),
                  ),
                  // type badge bottom-left over image
                  Positioned(
                    bottom: 10, left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: color.withAlpha(200),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(listing.icon, size: 11, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            listing.isGuesthouse ? 'Hotel / Guesthouse'
                                : listing.isRestaurant ? 'Restaurant'
                                : 'Transport',
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Bottom: details ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name
                  Text(
                    listing.businessName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16, height: 1.2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  _ListingSubtitle(listing: listing),
                  const SizedBox(height: 12),
                  // View details row
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded,
                          size: 13, color: AppColors.textFaint),
                      const SizedBox(width: 4),
                      Text(dest,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                      const Spacer(),
                      const Text('View details',
                          style: TextStyle(
                              fontSize: 12,
                              color: AppColors.summitGold,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_forward_ios_rounded,
                          size: 11, color: AppColors.summitGold),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListingSubtitle extends StatelessWidget {
  const _ListingSubtitle({required this.listing});
  final MockListing listing;

  @override
  Widget build(BuildContext context) {
    if (listing.isGuesthouse) {
      final rooms = listing.details['rooms'] as List<dynamic>? ?? [];
      if (rooms.isNotEmpty) {
        final minPrice = rooms
            .map((r) =>
                int.tryParse(r['offSeason']?.toString() ?? '') ?? 0)
            .where((p) => p > 0)
            .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
        if (minPrice == null) {
          return Text(
            '${rooms.length} room types',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          );
        }
        return Text(
          'From PKR ${_fmt(minPrice)}/night  ·  ${rooms.length} room types',
          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        );
      }
    } else if (listing.isRestaurant) {
      final cuisine = listing.details['cuisine'] as String? ?? '';
      final rawRange = listing.details['priceRange'] as String?;
      final priceRange = normalizePriceRange(rawRange) ?? rawRange ?? '';
      return Text(
        [cuisine, priceRange].where((s) => s.isNotEmpty).join('  ·  '),
        style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
      );
    } else {
      final routes = listing.details['routes'] as List<dynamic>? ?? [];
      if (routes.isNotEmpty) {
        return Text(
          '${routes.length} route${routes.length > 1 ? 's' : ''}  ·  '
          '${listing.details['serviceType'] ?? ''}',
          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        );
      }
    }
    return const SizedBox.shrink();
  }

  static String _fmt(int v) {
    if (v >= 1000) {
      return '${v ~/ 1000},${(v % 1000).toString().padLeft(3, '0')}';
    }
    return '$v';
  }
}

// ── Build itinerary bar ───────────────────────────────────────────────────────

class _BuildItineraryBar extends StatelessWidget {
  const _BuildItineraryBar({
    required this.count,
    required this.onTap,
    required this.onClear,
  });

  final int count;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.summitGold,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.summitGold.withAlpha(80),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.deepNight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                  color: AppColors.summitGold,
                  fontWeight: FontWeight.w800,
                  fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Build itinerary',
              style: TextStyle(
                  color: AppColors.deepNight,
                  fontWeight: FontWeight.w700,
                  fontSize: 15),
            ),
          ),
          GestureDetector(
            onTap: onClear,
            child: const Icon(Icons.close_rounded,
                color: AppColors.deepNight, size: 20),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onTap,
            child: const Icon(Icons.arrow_forward_rounded,
                color: AppColors.deepNight, size: 22),
          ),
        ],
      ),
    );
  }
}

// ── Shared filter widgets ─────────────────────────────────────────────────────

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.date,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final DateTime? date;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: date != null ? AppColors.summitGold : AppColors.glassBorder,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 15,
                color: date != null
                    ? AppColors.summitGold
                    : AppColors.textFaint),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(),
                      style: AppTheme.label.copyWith(fontSize: 9)),
                  Text(
                    date == null ? 'Choose' : formatDate(date!),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: date == null
                          ? AppColors.textFaint
                          : AppColors.textOnDark,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallStepper extends StatelessWidget {
  const _SmallStepper({
    required this.label,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.formatValue,
  });

  final String label;
  final IconData icon;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;
  final String Function(int)? formatValue;

  @override
  Widget build(BuildContext context) {
    final display = formatValue != null ? formatValue!(value) : '$value';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.textFaint),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(),
                    style: AppTheme.label.copyWith(fontSize: 9)),
                Text(display,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.remove_rounded, size: 14),
            onPressed: value > min
                ? () => onChanged((value - step).clamp(min, max))
                : null,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, size: 14),
            onPressed: value < max
                ? () => onChanged((value + step).clamp(min, max))
                : null,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Trips tab
// ─────────────────────────────────────────────────────────────────────────────

class _TripsTab extends StatefulWidget {
  const _TripsTab({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  State<_TripsTab> createState() => _TripsTabState();
}

class _TripsTabState extends State<_TripsTab> {
  Future<void> _deleteItinerary(String id) async {
    try {
      await MockStore.removeItinerary(id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red.shade900,
          duration: const Duration(seconds: 8),
          content: Text('Removed on this device, but Supabase failed: $e'),
        ));
      }
    }
    if (mounted) {
      setState(() {});
      widget.onRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final itineraries = MockStore.savedItineraries;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MY TRIPS', style: AppTheme.label),
                    SizedBox(height: 6),
                    Text('Saved Itineraries', style: AppTheme.display),
                  ],
                ),
              ),
              Icon(Icons.map_rounded, color: AppColors.summitGold, size: 32),
            ],
          ),
          const SizedBox(height: 6),
          const Text('Your plans, available offline.', style: AppTheme.body),
          const SizedBox(height: 16),
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.summitGold,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.explore_rounded,
                      color: AppColors.deepNight, size: 20),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Plan a new trip',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      Text('Destinations, dates & budget.',
                          style: AppTheme.body),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    SmoothPageRoute(builder: (_) => const TripPlanScreen()),
                  ),
                  child: const Text('Go',
                      style: TextStyle(color: AppColors.summitGold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (itineraries.isEmpty)
            GlassCard(
              padding:
                  const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              child: const Column(
                children: [
                  Icon(Icons.luggage_rounded,
                      color: AppColors.summitGold, size: 44),
                  SizedBox(height: 14),
                  Text('No saved trips yet',
                      style: AppTheme.title, textAlign: TextAlign.center),
                  SizedBox(height: 8),
                  Text(
                    'Explore listings, add them to a trip, and build your itinerary.',
                    style: AppTheme.body,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            for (final itin in itineraries) ...[
              _ItineraryDetailCard(
                itinerary: itin,
                onDelete: () => _deleteItinerary(itin.id),
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _ItineraryDetailCard extends StatelessWidget {
  const _ItineraryDetailCard({required this.itinerary, this.onDelete});

  final SavedItinerary itinerary;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      strong: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(itinerary.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(itinerary.destinations.join(' → '),
                        style: const TextStyle(
                            color: AppColors.summitGold,
                            fontWeight: FontWeight.w600,
                            fontSize: 13)),
                  ],
                ),
              ),
              if (itinerary.overBudget)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x33E9A82C),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('Over budget',
                      style: TextStyle(
                          color: Color(0xFFE9A82C),
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
              if (onDelete != null)
                GestureDetector(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: AppColors.midnight,
                      title: const Text('Remove trip?',
                          style: TextStyle(color: AppColors.textOnDark)),
                      content: const Text(
                          'This trip will be moved to your Saved History.',
                          style: TextStyle(color: AppColors.textMuted)),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel',
                              style: TextStyle(color: AppColors.textMuted)),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            onDelete!();
                          },
                          child: const Text('Remove',
                              style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                  child: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.textFaint, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(
                  label: 'Dates',
                  value:
                      '${formatDateShort(itinerary.startDate)} – ${formatDateShort(itinerary.endDate)}'),
              const SizedBox(width: 16),
              _Stat(
                  label: 'Group',
                  value: '${itinerary.groupSize} people'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Stat(
                  label: 'Total cost',
                  value: formatPkr(itinerary.totalCost)),
              const SizedBox(width: 16),
              _Stat(
                  label: 'Per person',
                  value: formatPkr(itinerary.costPerPerson)),
            ],
          ),
          const Divider(color: AppColors.glassBorder, height: 24),
          Text('${itinerary.items.length} items in itinerary',
              style: AppTheme.body),
          const SizedBox(height: 10),
          ...List.generate(
            itinerary.items.length,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ItineraryItemCard(
                item: itinerary.items[i],
                onDeleteItinerary: onDelete,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Itinerary item card (trips grid) ─────────────────────────────────────────

class _ItineraryItemCard extends StatelessWidget {
  const _ItineraryItemCard({required this.item, this.onDeleteItinerary});
  final ItineraryItem item;
  final VoidCallback? onDeleteItinerary;

  @override
  Widget build(BuildContext context) {
    final color = MockStore.destinationColor(item.destination);
    // Try to find the full listing for the detail popup
    final listing = item.listingId != null
        ? MockStore.listings.where((l) => l.id == item.listingId).firstOrNull
        : MockStore.listings.where((l) => l.businessName == item.title).firstOrNull;

    return GestureDetector(
      onTap: listing != null
          ? () => ListingDetailSheet.show(
              context,
              listing,
              route: item.route,
              isInTrip: true,
              onAddToTrip: () {},
              onRemoveFromTrip: onDeleteItinerary != null
                  ? () {
                      Navigator.of(context).pop();
                      onDeleteItinerary!();
                    }
                  : null,
            )
          : item.route != null
              ? () => showRouteDetailsSheet(context,
                  title: item.title, leg: item.route!)
              : null,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.glassBorder),
          color: AppColors.glassFill,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top photo
            SizedBox(
              height: 160,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(
                      url: item.imageUrl,
                      icon: item.icon,
                      color: color,
                      iconSize: 44),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withAlpha(140)],
                          stops: const [0.4, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10, left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                      child: Text(item.destination,
                          style: const TextStyle(
                              fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Positioned(
                    bottom: 10, left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                          color: color.withAlpha(200), borderRadius: BorderRadius.circular(8)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(item.icon, size: 10, color: Colors.white),
                        const SizedBox(width: 4),
                        Text(
                          item.type == 'guesthouse' ? 'Hotel'
                              : item.type == 'restaurant' ? 'Food'
                              : 'Transport',
                          style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
            // Details
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  if (item.roomSummaryText.isNotEmpty) ...[
                    Row(children: [
                      const Icon(Icons.bed_outlined,
                          size: 14, color: AppColors.summitGold),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(item.roomSummaryText,
                            key: const ValueKey('trip_room_summary'),
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.summitGold,
                                fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                    const SizedBox(height: 4),
                  ],
                  Text(item.description,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded, size: 13, color: AppColors.textFaint),
                      const SizedBox(width: 3),
                      Text(item.destination,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      const Spacer(),
                      Text(formatPkr(item.totalPricePkr),
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.summitGold, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTheme.label),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppColors.textOnDark)),
      ],
    );
  }
}

void _showItineraryDetail(BuildContext context, SavedItinerary itin) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (ctx, ctrl) => Container(
        decoration: const BoxDecoration(
          color: AppColors.midnight,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.glassBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: ctrl,
                padding: const EdgeInsets.all(16),
                child: _ItineraryDetailCard(itinerary: itin),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void _showSavedHistory(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (_, ctrl) => Container(
        decoration: const BoxDecoration(
          color: AppColors.midnight,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.glassBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  const Icon(Icons.history_rounded, color: AppColors.summitGold, size: 22),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Saved History',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                        Text('Trips you removed from My Trips',
                            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: AppColors.glassBorder),
            Expanded(
              child: MockStore.tripHistory.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.history_rounded, color: AppColors.textFaint, size: 44),
                          SizedBox(height: 14),
                          Text('No history yet',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 15)),
                          SizedBox(height: 6),
                          Text('Removed trips appear here.',
                              style: TextStyle(color: AppColors.textFaint, fontSize: 13)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: ctrl,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      itemCount: MockStore.tripHistory.length,
                      itemBuilder: (ctx, i) {
                        final itin = MockStore.tripHistory[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GestureDetector(
                            onTap: () => _showItineraryDetail(ctx, itin),
                            child: GlassCard(
                              strong: true,
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(itin.title,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                      ),
                                      const Icon(Icons.chevron_right_rounded,
                                          size: 18, color: AppColors.textFaint),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(itin.destinations.join(' → '),
                                      style: const TextStyle(color: AppColors.summitGold, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(
                                        '${formatDateShort(itin.startDate)} – ${formatDateShort(itin.endDate)}',
                                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                      ),
                                      const Spacer(),
                                      Text(formatPkr(itin.totalCost),
                                          style: const TextStyle(color: AppColors.summitGold, fontWeight: FontWeight.w700, fontSize: 13)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Account tab
// ─────────────────────────────────────────────────────────────────────────────

class _AccountTab extends StatelessWidget {
  const _AccountTab({required this.name, required this.onReplayTour});

  final String name;
  final Future<void> Function() onReplayTour;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
        children: [
          const Text('ACCOUNT', style: AppTheme.label),
          const SizedBox(height: 6),
          const Text('Your Profile', style: AppTheme.display),
          const SizedBox(height: 20),
          GlassCard(
            strong: true,
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.summitGold,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'T',
                    style: const TextStyle(
                        color: AppColors.deepNight,
                        fontSize: 24,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isNotEmpty ? name : 'Traveler',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 17)),
                      const SizedBox(height: 2),
                      const Text('Traveler account', style: AppTheme.body),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _MenuItem(
                  icon: Icons.storefront_outlined,
                  title: 'Provider Dashboard',
                  subtitle: 'Manage your listings',
                  onTap: () => Navigator.of(context).push<void>(
                    SmoothPageRoute(
                        builder: (_) => const ProviderDashboardScreen()),
                  ),
                ),
                const Divider(color: AppColors.glassBorder, height: 1),
                _MenuItem(
                  icon: Icons.history_rounded,
                  title: 'Saved History',
                  subtitle:
                      '${MockStore.tripHistory.length} removed trip${MockStore.tripHistory.length == 1 ? '' : 's'}',
                  onTap: () => _showSavedHistory(context),
                ),
                const Divider(color: AppColors.glassBorder, height: 1),
                _MenuItem(
                  icon: Icons.tour_outlined,
                  title: 'App Tour',
                  subtitle: 'Replay the guided walkthrough',
                  onTap: () async {
                    await onReplayTour();
                  },
                ),
                const Divider(color: AppColors.glassBorder, height: 1),
                _MenuItem(
                  icon: Icons.logout_rounded,
                  title: 'Sign out',
                  subtitle: 'Return to the welcome screen',
                  onTap: () async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.remove('session_logged_in');
                    await prefs.remove('session_is_admin');
                    await prefs.remove('session_name');
                    await Supabase.instance.client.auth.signOut();
                    MockStore.currentProviderId = '';
                    MockStore.isAdminSession = false;
                    MockStore.clearItineraryCache();
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        SmoothPageRoute<void>(
                          builder: (_) => const AuthLandingScreen(),
                        ),
                        (route) => false,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Travel Planner v1.0\n'
            'For trip planning in Gilgit-Baltistan and northern Pakistan.\n'
            'Listings are verified by our admin team.',
            style: AppTheme.body,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppColors.summitGold, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14.5)),
                  Text(subtitle, style: AppTheme.body),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.textFaint, size: 20),
          ],
        ),
      ),
    );
  }
}
