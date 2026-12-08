import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'glass_card.dart';
import 'itinerary_screen.dart';
import 'listing_photo.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'room_selector_sheet.dart';
import 'route_timeline.dart';

/// Screen 2 of the planning flow.
/// Shows accommodation, transport and food options for each destination,
/// filtered and sorted by price. Tracks running total vs budget.
class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key, required this.requirements});

  final TripRequirements requirements;

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Set<String> _selected = {};

  // All options keyed by id
  late final Map<String, SuggestionOption> _allOptions;

  TripRequirements get req => widget.requirements;

  @override
  void initState() {
    super.initState();
    _tabController =
        TabController(length: 3, vsync: this);

    // Build all options once
    final map = <String, SuggestionOption>{};
    for (final dest in req.destinations) {
      for (final opt in MockStore.suggestionsFor(req, dest)) {
        map[opt.id] = opt;
      }
    }
    _allOptions = map;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _runningTotal => _selected.fold(0, (sum, id) {
        final opt = _allOptions[id];
        return opt == null ? sum : sum + opt.calculatedTotal;
      });

  bool get _overBudget => _runningTotal > req.budgetPkr;
  int get _remaining => req.budgetPkr - _runningTotal;

  List<SuggestionOption> _optionsOf(String type) => _allOptions.values
      .where((o) => o.type == type)
      .toList()
    ..sort((a, b) => a.calculatedTotal.compareTo(b.calculatedTotal));

  /// One card per property: pick room types and quantities in a sheet, then
  /// the option's total becomes the exact cost of those rooms.
  void _openRooms(SuggestionOption opt) {
    final current = _allOptions[opt.id] ?? opt;
    final isSelected = _selected.contains(current.id);
    RoomSelectorSheet.show(
      context,
      option: current,
      groupSize: req.groupSize,
      budgetPkr: req.budgetPkr,
      otherSelectedTotal:
          _runningTotal - (isSelected ? current.calculatedTotal : 0),
      isSelected: isSelected,
      onConfirm: (rooms) => setState(() {
        _allOptions[current.id] = current.withRooms(rooms);
        _selected.add(current.id);
      }),
      onRemove: () => setState(() => _selected.remove(current.id)),
    );
  }

  /// Transport: ride the route the other way (End → Start). The option is
  /// replaced by the reversed one and stays selected if it was.
  void _swapDirection(SuggestionOption opt) {
    final current = _allOptions[opt.id] ?? opt;
    final flipped = current.withReversedRoute();
    if (identical(flipped, current)) return;
    setState(() {
      final wasSelected = _selected.remove(current.id);
      _allOptions.remove(current.id);
      _allOptions[flipped.id] = flipped;
      if (wasSelected) _selected.add(flipped.id);
    });
  }

  void _buildItinerary() {
    final selectedOptions =
        _selected.map((id) => _allOptions[id]!).toList();
    Navigator.of(context).push<void>(
      SmoothPageRoute(
        builder: (_) => ItineraryScreen(
          requirements: req,
          selectedOptions: selectedOptions,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: BackdropLayer()),
          SafeArea(
            child: Column(
              children: [
                _buildAppBar(),
                _buildBudgetBar(),
                _buildTabBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _OptionsTabContent(
                        type: 'accommodation',
                        options: _optionsOf('accommodation'),
                        selected: _selected,
                        onToggle: (id) => setState(() {
                          _selected.contains(id)
                              ? _selected.remove(id)
                              : _selected.add(id);
                        }),
                        onOpenRooms: _openRooms,
                        requirements: req,
                        emptyMessage: 'No approved guesthouses found for the '
                            'selected destinations yet.',
                        emptyIcon: Icons.hotel_outlined,
                      ),
                      _OptionsTabContent(
                        type: 'transport',
                        options: _optionsOf('transport'),
                        selected: _selected,
                        onToggle: (id) => setState(() {
                          _selected.contains(id)
                              ? _selected.remove(id)
                              : _selected.add(id);
                        }),
                        onSwapRoute: _swapDirection,
                        requirements: req,
                        emptyMessage:
                            'No approved transport services found for the '
                            'selected destinations yet.',
                        emptyIcon: Icons.directions_car_outlined,
                      ),
                      _OptionsTabContent(
                        type: 'food',
                        options: _optionsOf('food'),
                        selected: _selected,
                        onToggle: (id) => setState(() {
                          _selected.contains(id)
                              ? _selected.remove(id)
                              : _selected.add(id);
                        }),
                        requirements: req,
                        emptyMessage:
                            'No food options found for the selected destinations.',
                        emptyIcon: Icons.restaurant_outlined,
                      ),
                    ],
                  ),
                ),
                _buildBottomBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.glassFill,
              ),
              child: const Icon(Icons.arrow_back_rounded,
                  size: 20, color: AppColors.textOnDark),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(req.destinations.join(' · '),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.summitGold)),
                Text(
                  '${formatDate(req.startDate)} – ${formatDate(req.endDate)}'
                  ' · ${req.groupSize} ${req.groupSize == 1 ? 'person' : 'people'}',
                  style: AppTheme.body,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetBar() {
    final pct = (req.budgetPkr > 0
            ? (_runningTotal / req.budgetPkr).clamp(0.0, 1.0)
            : 0.0)
        .toDouble();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        borderColor:
            _overBudget ? AppColors.danger : AppColors.glassBorder,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _selected.isEmpty
                      ? 'Budget: ${formatPkr(req.budgetPkr)}'
                      : _overBudget
                          ? '⚠ Over budget by ${formatPkr(-_remaining)}'
                          : '${formatPkr(_remaining)} remaining',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: _overBudget ? AppColors.danger : AppColors.textOnDark,
                  ),
                ),
                Text(
                  'Selected: ${formatPkr(_runningTotal)} / ${formatPkr(req.budgetPkr)}',
                  style: AppTheme.body,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 6,
                backgroundColor: AppColors.glassFillStrong,
                color: _overBudget ? AppColors.danger : AppColors.summitGold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: TabBar(
          controller: _tabController,
          indicator: BoxDecoration(
            color: AppColors.summitGold,
            borderRadius: BorderRadius.circular(12),
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          labelColor: AppColors.deepNight,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 13),
          dividerColor: Colors.transparent,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.hotel_outlined, size: 16),
                  const SizedBox(width: 5),
                  const Text('Stays'),
                  const SizedBox(width: 4),
                  _CountBadge(
                      count: _optionsOf('accommodation')
                          .where((o) => _selected.contains(o.id))
                          .length),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.directions_car_outlined, size: 16),
                  const SizedBox(width: 5),
                  const Text('Travel'),
                  const SizedBox(width: 4),
                  _CountBadge(
                      count: _optionsOf('transport')
                          .where((o) => _selected.contains(o.id))
                          .length),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.restaurant_outlined, size: 16),
                  const SizedBox(width: 5),
                  const Text('Food'),
                  const SizedBox(width: 4),
                  _CountBadge(
                      count: _optionsOf('food')
                          .where((o) => _selected.contains(o.id))
                          .length),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_overBudget)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x1AE57373),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.danger),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppColors.danger, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Your selected options exceed your budget by '
                        '${formatPkr(-_remaining)}. '
                        'Remove some items or increase your budget.',
                        style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 12.5,
                            height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          PrimaryButton(
            label: _selected.isEmpty
                ? 'Select options to build itinerary'
                : 'Build itinerary (${_selected.length} items)',
            icon: Icons.list_alt_rounded,
            onPressed: _selected.isEmpty ? null : _buildItinerary,
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.glassFillStrong,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$count',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}

// ─────────────────────────────────────────────
// Options list for a single type tab
// ─────────────────────────────────────────────

class _OptionsTabContent extends StatelessWidget {
  const _OptionsTabContent({
    required this.type,
    required this.options,
    required this.selected,
    required this.onToggle,
    required this.requirements,
    required this.emptyMessage,
    required this.emptyIcon,
    this.onOpenRooms,
    this.onSwapRoute,
  });

  /// Transport: reverse the direction of a route option.
  final ValueChanged<SuggestionOption>? onSwapRoute;

  final String type;
  final List<SuggestionOption> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  /// Hotels: opens the room & quantity selector for that property.
  final ValueChanged<SuggestionOption>? onOpenRooms;
  final TripRequirements requirements;
  final String emptyMessage;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(emptyIcon, color: AppColors.summitGold, size: 44),
              const SizedBox(height: 14),
              Text(emptyMessage,
                  style: AppTheme.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    // Group by destination
    final byDest = <String, List<SuggestionOption>>{};
    for (final o in options) {
      byDest.putIfAbsent(o.destination, () => []).add(o);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      children: [
        for (final dest in requirements.destinations) ...[
          if (byDest.containsKey(dest)) ...[
            _DestHeader(destination: dest, nights: requirements.nightsPerDest),
            const SizedBox(height: 8),
            for (final opt in byDest[dest]!) ...[
              _OptionCard(
                option: opt,
                selected: selected.contains(opt.id),
                onToggle: () => onToggle(opt.id),
                onOpenRooms:
                    onOpenRooms == null ? null : () => onOpenRooms!(opt),
                onSwapRoute: onSwapRoute == null || opt.route == null
                    ? null
                    : () => onSwapRoute!(opt),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
          ],
        ],
      ],
    );
  }
}

class _DestHeader extends StatelessWidget {
  const _DestHeader({required this.destination, required this.nights});

  final String destination;
  final int nights;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.place_outlined,
            size: 16, color: AppColors.summitGold),
        const SizedBox(width: 6),
        Text(destination,
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppColors.summitGold)),
        const SizedBox(width: 6),
        Text('$nights nights',
            style: const TextStyle(
                fontSize: 12.5, color: AppColors.textMuted)),
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.option,
    required this.selected,
    required this.onToggle,
    this.onOpenRooms,
    this.onSwapRoute,
  });

  final SuggestionOption option;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback? onOpenRooms;
  final VoidCallback? onSwapRoute;

  bool get _isHotel => option.type == 'accommodation' && onOpenRooms != null;

  String get _typeLabel {
    switch (option.type) {
      case 'accommodation':
        return 'Hotel / Guesthouse';
      case 'food':
        return 'Restaurant';
      case 'transport':
        return 'Transport';
      default:
        return option.type;
    }
  }

  void _handleAddButton(BuildContext context) {
    if (_isHotel) {
      onOpenRooms!();
    } else if (option.type == 'food') {
      _showFoodDetailSheet(context);
    } else {
      onToggle();
    }
  }

  void _showFoodDetailSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FoodDetailSheet(
        option: option,
        isSelected: selected,
        onToggle: onToggle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppColors.summitGold : AppColors.glassBorder,
          width: selected ? 1.8 : 1.0,
        ),
        color: AppColors.glassFill,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Photo top
          GestureDetector(
            onTap: () => _handleAddButton(context),
            child: SizedBox(
              height: 185,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(url: option.imageUrl, icon: option.icon),
                  // Gradient overlay
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.45, 1.0],
                        colors: [
                          Color(0x44000000),
                          Color(0x00000000),
                          Color(0xBB000000),
                        ],
                      ),
                    ),
                  ),
                  // Destination badge top-left
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(option.destination,
                          style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  // Selection circle top-right
                  Positioned(
                    top: 8,
                    right: 8,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      height: 30,
                      width: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? AppColors.summitGold
                            : Colors.black38,
                        border: Border.all(
                          color: selected
                              ? AppColors.summitGold
                              : Colors.white54,
                          width: 1.6,
                        ),
                      ),
                      child: selected
                          ? const Icon(Icons.check_rounded,
                              size: 16, color: AppColors.deepNight)
                          : null,
                    ),
                  ),
                  // Type badge bottom-left
                  Positioned(
                    bottom: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(_typeLabel,
                          style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Details section
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(option.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 4),
                Text(option.description,
                    style: AppTheme.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                if (option.route != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        TextButton.icon(
                          key: const ValueKey('route_details'),
                          onPressed: () => showRouteDetailsSheet(context,
                              title: option.title, leg: option.route!),
                          icon: const Icon(Icons.timeline_rounded, size: 16),
                          label: Text(option.route!.hasStops
                              ? 'View ${option.route!.stops.length} stop${option.route!.stops.length == 1 ? '' : 's'}'
                              : 'Route details'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.summitGold,
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        const Spacer(),
                        if (onSwapRoute != null)
                          IconButton(
                            key: const ValueKey('swap_route'),
                            tooltip: 'Travel the other way',
                            onPressed: onSwapRoute,
                            icon: const Icon(Icons.swap_horiz_rounded,
                                color: AppColors.summitGold),
                          ),
                      ],
                    ),
                  ),
                if (_isHotel && option.roomOffers.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Rooms: ${option.roomOffers.map((o) => o.type).join(' · ')}',
                    key: const ValueKey('room_types'),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (_isHotel && selected && option.roomSummaryText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.bed_outlined,
                            size: 15, color: AppColors.summitGold),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(option.roomSummaryText,
                              key: const ValueKey('card_room_summary'),
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.summitGold,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.glassFillStrong,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(option.priceLabel,
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600)),
                    ),
                    const Spacer(),
                    Text(formatPkr(option.calculatedTotal),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: selected
                                ? AppColors.summitGold
                                : AppColors.textOnDark)),
                    const SizedBox(width: 4),
                    Text(_isHotel && !selected ? 'est. stay' : 'total',
                        style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textFaint)),
                  ],
                ),
                const SizedBox(height: 12),
                // Add to Itinerary button
                SizedBox(
                  width: double.infinity,
                  child: selected
                      ? OutlinedButton.icon(
                          onPressed: _isHotel ? onOpenRooms : onToggle,
                          icon: Icon(
                              _isHotel
                                  ? Icons.edit_outlined
                                  : Icons.check_circle_rounded,
                              size: 16),
                          label: Text(_isHotel
                              ? 'Added · Edit Rooms'
                              : 'Added to Itinerary'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.summitGold,
                            side: const BorderSide(
                                color: AppColors.summitGold, width: 1.4),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        )
                      : ElevatedButton.icon(
                          onPressed: () => _handleAddButton(context),
                          icon: Icon(
                            option.type == 'accommodation'
                                ? Icons.bed_rounded
                                : option.type == 'food'
                                    ? Icons.restaurant_menu_rounded
                                    : Icons.add_rounded,
                            size: 16,
                          ),
                          label: Text(
                            option.type == 'accommodation'
                                ? 'View Rooms & Add'
                                : option.type == 'food'
                                    ? 'View Menu & Add'
                                    : 'Add to Itinerary',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.summitGold,
                            foregroundColor: AppColors.deepNight,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Food detail bottom sheet
// ─────────────────────────────────────────────

class _FoodDetailSheet extends StatelessWidget {
  const _FoodDetailSheet({
    required this.option,
    required this.isSelected,
    required this.onToggle,
  });

  final SuggestionOption option;
  final bool isSelected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.85;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: AppColors.deepNight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: AppColors.glassBorder),
          left: BorderSide(color: AppColors.glassBorder),
          right: BorderSide(color: AppColors.glassBorder),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.glassFillStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Photo
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: ListingPhoto(url: option.imageUrl, icon: option.icon),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      color: AppColors.textOnDark),
                ),
                const SizedBox(height: 6),
                Text(option.description, style: AppTheme.body),
                const SizedBox(height: 16),
                _InfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Destination',
                  value: option.destination,
                ),
                const SizedBox(height: 8),
                _InfoRow(
                  icon: Icons.payments_outlined,
                  label: 'Price',
                  value: option.priceLabel,
                ),
                const SizedBox(height: 8),
                _InfoRow(
                  icon: Icons.receipt_long_outlined,
                  label: 'Estimated total',
                  value: formatPkr(option.calculatedTotal),
                  highlight: true,
                ),
                if (option.menuItems.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Row(
                    children: [
                      Icon(Icons.menu_book_rounded,
                          size: 15, color: AppColors.summitGold),
                      SizedBox(width: 6),
                      Text('MENU',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: AppColors.summitGold)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...option.menuItems.map((item) {
                    final name = item['name'] as String? ?? '';
                    final desc = item['description'] as String? ?? '';
                    final price = (item['price'] as num?)?.toInt() ?? 0;
                    final cat = item['category'] as String? ?? '';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name,
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textOnDark)),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: AppColors.glassFillStrong,
                                        borderRadius:
                                            BorderRadius.circular(4),
                                      ),
                                      child: Text(cat,
                                          style: const TextStyle(
                                              fontSize: 9.5,
                                              color: AppColors.textFaint)),
                                    ),
                                  ],
                                ),
                                if (desc.isNotEmpty)
                                  Text(desc,
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textMuted,
                                          height: 1.3)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('PKR $price',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textOnDark)),
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textMuted,
                          side: const BorderSide(color: AppColors.glassBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          onToggle();
                          Navigator.of(context).pop();
                        },
                        icon: Icon(
                          isSelected
                              ? Icons.remove_circle_outline_rounded
                              : Icons.add_rounded,
                          size: 18,
                        ),
                        label: Text(isSelected
                            ? 'Remove from Itinerary'
                            : 'Add to Itinerary'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isSelected
                              ? const Color(0xFFE57373)
                              : AppColors.summitGold,
                          foregroundColor: isSelected
                              ? Colors.white
                              : AppColors.deepNight,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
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
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon,
            size: 16,
            color: highlight ? AppColors.summitGold : AppColors.textMuted),
        const SizedBox(width: 8),
        Text(label,
            style: const TextStyle(
                fontSize: 13.5, color: AppColors.textMuted)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: highlight ? AppColors.summitGold : AppColors.textOnDark,
          ),
        ),
      ],
    );
  }
}
