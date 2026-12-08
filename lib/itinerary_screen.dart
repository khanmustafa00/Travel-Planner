import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'glass_card.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'route_timeline.dart';

/// Screen 3 of the planning flow.
/// Shows the day-by-day itinerary from selected options, computes total and
/// per-person cost, warns if over budget, and lets the traveler save offline.
class ItineraryScreen extends StatefulWidget {
  const ItineraryScreen({
    super.key,
    required this.requirements,
    required this.selectedOptions,
  });

  final TripRequirements requirements;
  final List<SuggestionOption> selectedOptions;

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  bool _saving = false;
  bool _saved = false;

  TripRequirements get req => widget.requirements;

  List<ItineraryItem> get _items => widget.selectedOptions
      .map((o) => ItineraryItem(
            destination: o.destination,
            type: o.type == 'accommodation'
                ? 'guesthouse'
                : o.type == 'food'
                    ? 'restaurant'
                    : 'transport',
            title: o.title,
            description: o.description,
            totalPricePkr: o.calculatedTotal,
            icon: o.icon,
            listingId: o.listingId ?? o.id,
            photoUrl: o.photoUrl,
            selectedRooms: o.selectedRooms,
            nights: o.nights,
            route: o.route,
          ))
      .toList();

  int get _totalCost =>
      _items.fold(0, (sum, item) => sum + item.totalPricePkr);

  int get _costPerPerson =>
      req.groupSize > 0 ? (_totalCost / req.groupSize).ceil() : _totalCost;

  bool get _overBudget => _totalCost > req.budgetPkr;

  String get _itineraryTitle {
    if (req.destinations.isEmpty) return 'My Trip';
    if (req.destinations.length == 1) return '${req.destinations.first} Trip';
    return '${req.destinations.first} & ${req.destinations.length - 1} more';
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);

    final itinerary = SavedItinerary(
      id: MockStore.nextItineraryId(),
      title: _itineraryTitle,
      destinations: req.destinations,
      startDate: req.startDate,
      endDate: req.endDate,
      groupSize: req.groupSize,
      budgetPkr: req.budgetPkr,
      items: _items,
      savedAt: DateTime.now(),
    );

    try {
      await MockStore.saveItinerary(itinerary);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red.shade900,
          duration: const Duration(seconds: 8),
          content: Text('Saved on this device, but Supabase failed: $e'),
        ));
      }
      return;
    }

    if (mounted) {
      setState(() {
        _saving = false;
        _saved = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.midnight,
          content: Text('Itinerary saved — available offline in My Trips.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<ItineraryItem>>{};
    for (final item in _items) {
      grouped.putIfAbsent(item.destination, () => []).add(item);
    }

    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: BackdropLayer()),
          SafeArea(
            child: Column(
              children: [
                _buildAppBar(context),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    children: [
                      // Cost summary card
                      _CostSummaryCard(
                        totalCost: _totalCost,
                        budgetPkr: req.budgetPkr,
                        costPerPerson: _costPerPerson,
                        groupSize: req.groupSize,
                        overBudget: _overBudget,
                        nights: req.nights,
                      ),
                      const SizedBox(height: 16),

                      // Budget warning
                      if (_overBudget)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0x1AE57373),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.danger),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.warning_amber_rounded,
                                    color: AppColors.danger, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Your selection exceeds the budget by '
                                    '${formatPkr(_totalCost - req.budgetPkr)}. '
                                    'Go back and remove some items to stay within '
                                    '${formatPkr(req.budgetPkr)}.',
                                    style: const TextStyle(
                                        color: AppColors.danger,
                                        fontSize: 13.5,
                                        height: 1.4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Day-by-day breakdown
                      if (_items.isEmpty)
                        const GlassCard(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'No items selected. Go back to pick options.',
                              style: AppTheme.body,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),

                      for (final dest in req.destinations) ...[
                        if (grouped.containsKey(dest)) ...[
                          _DestinationSection(
                            destination: dest,
                            items: grouped[dest]!,
                            nights: req.nightsPerDest,
                            startDate: req.startDate,
                            destIndex:
                                req.destinations.indexOf(dest),
                          ),
                          const SizedBox(height: 14),
                        ],
                      ],
                    ],
                  ),
                ),
                // Bottom action bar
                _buildBottomBar(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
                const Text('YOUR ITINERARY', style: AppTheme.label),
                const SizedBox(height: 2),
                Text(_itineraryTitle,
                    style: AppTheme.title),
              ],
            ),
          ),
          const Icon(Icons.list_alt_rounded,
              color: AppColors.summitGold, size: 26),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.midnight,
        border: Border(
            top: BorderSide(color: AppColors.glassBorder)),
      ),
      child: PrimaryButton(
        label: _saved
            ? 'Saved — go to My Trips'
            : _saving
                ? 'Saving…'
                : 'Save for offline use',
        icon: _saved ? Icons.check_rounded : Icons.download_rounded,
        loading: _saving,
        onPressed: _saving
            ? null
            : _saved
                ? () => Navigator.of(context).popUntil((r) => r.isFirst)
                : _save,
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Cost summary card
// ─────────────────────────────────────────────

class _CostSummaryCard extends StatelessWidget {
  const _CostSummaryCard({
    required this.totalCost,
    required this.budgetPkr,
    required this.costPerPerson,
    required this.groupSize,
    required this.overBudget,
    required this.nights,
  });

  final int totalCost;
  final int budgetPkr;
  final int costPerPerson;
  final int groupSize;
  final bool overBudget;
  final int nights;

  double get _pct =>
      budgetPkr > 0 ? (totalCost / budgetPkr).clamp(0.0, 1.5) : 0.0;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      strong: true,
      borderColor: overBudget ? AppColors.danger : AppColors.glassBorderBright,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('COST SUMMARY', style: AppTheme.label),
              const Spacer(),
              if (overBudget)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x1AE57373),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.danger),
                  ),
                  child: const Text('OVER BUDGET',
                      style: TextStyle(
                          color: AppColors.danger,
                          fontSize: 10,
                          fontWeight: FontWeight.w700)),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x1A4CAF50),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: const Color(0xFF4CAF50)),
                  ),
                  child: const Text('WITHIN BUDGET',
                      style: TextStyle(
                          color: Color(0xFF4CAF50),
                          fontSize: 10,
                          fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatPkr(totalCost),
                  style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textOnDark,
                      letterSpacing: -0.5)),
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text('total',
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _SummaryChip(
                label: 'Per person',
                value: formatPkr(costPerPerson),
              ),
              const SizedBox(width: 10),
              _SummaryChip(
                label: 'Budget',
                value: formatPkr(budgetPkr),
              ),
              const SizedBox(width: 10),
              _SummaryChip(
                label: 'Nights',
                value: '$nights',
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _pct,
              minHeight: 6,
              backgroundColor: AppColors.glassFillStrong,
              color: overBudget ? AppColors.danger : AppColors.summitGold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            overBudget
                ? 'Over budget by ${formatPkr(totalCost - budgetPkr)}'
                : '${formatPkr(budgetPkr - totalCost)} of budget remaining',
            style: TextStyle(
              fontSize: 12.5,
              color: overBudget ? AppColors.danger : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(
                    fontSize: 9,
                    letterSpacing: 0.6,
                    color: AppColors.textFaint,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.textOnDark)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Per-destination section
// ─────────────────────────────────────────────

class _DestinationSection extends StatelessWidget {
  const _DestinationSection({
    required this.destination,
    required this.items,
    required this.nights,
    required this.startDate,
    required this.destIndex,
  });

  final String destination;
  final List<ItineraryItem> items;
  final int nights;
  final DateTime startDate;
  final int destIndex;

  DateTime get _arrivalDate =>
      startDate.add(Duration(days: destIndex * nights));

  @override
  Widget build(BuildContext context) {
    final subtotal = items.fold(0, (s, i) => s + i.totalPricePkr);

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.summitGold,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text('${destIndex + 1}',
                      style: const TextStyle(
                          color: AppColors.deepNight,
                          fontWeight: FontWeight.w800,
                          fontSize: 14)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(destination,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppColors.summitGold)),
                    Text(
                      '${formatDate(_arrivalDate)} · $nights nights',
                      style: AppTheme.body,
                    ),
                  ],
                ),
              ),
              Text(formatPkr(subtotal),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.textOnDark)),
            ],
          ),
          const Divider(color: AppColors.glassBorder, height: 20),
          for (final item in items) ...[
            _ItineraryItemRow(item: item),
            if (item != items.last) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _ItineraryItemRow extends StatelessWidget {
  const _ItineraryItemRow({required this.item});

  final ItineraryItem item;

  @override
  Widget build(BuildContext context) {
    final leg = item.route;
    final row = _row();
    if (leg == null) return row;
    // Transport: the row shows only Start → End; tap for every stop.
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showRouteDetailsSheet(context, title: item.title, leg: leg),
      child: row,
    );
  }

  Widget _row() {
    final leg = item.route;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: AppColors.glassFillStrong,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(item.icon, size: 16, color: AppColors.summitGold),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13.5)),
              if (item.roomSummaryText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(item.roomSummaryText,
                      key: const ValueKey('room_summary'),
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.summitGold,
                          fontWeight: FontWeight.w600)),
                ),
              if (item.description.isNotEmpty)
                Text(item.description,
                    style: AppTheme.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              if (leg != null && leg.hasStops)
                const Text('Tap to see every stop',
                    style: TextStyle(
                        fontSize: 11.5, color: AppColors.summitGold)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          formatPkr(item.totalPricePkr),
          style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: AppColors.textOnDark),
        ),
      ],
    );
  }
}
