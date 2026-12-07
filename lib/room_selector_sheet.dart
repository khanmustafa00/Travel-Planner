import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'listing_photo.dart';
import 'mock_data.dart';

/// Bottom sheet for ONE hotel / guesthouse: pick room types and how many of
/// each, see `Type × Qty × Nights` line items, the stay total and how it fits
/// the trip budget, then add (or update / remove) the single itinerary card.
class RoomSelectorSheet extends StatefulWidget {
  const RoomSelectorSheet({
    super.key,
    required this.option,
    required this.groupSize,
    required this.budgetPkr,
    required this.otherSelectedTotal,
    required this.isSelected,
    required this.onConfirm,
    required this.onRemove,
  });

  /// The hotel option (its [SuggestionOption.roomOffers] and current choice).
  final SuggestionOption option;
  final int groupSize;
  final int budgetPkr;

  /// Everything else already selected for the trip (other hotels, transport,
  /// food), so the budget line shows what is really left.
  final int otherSelectedTotal;
  final bool isSelected;
  final ValueChanged<List<RoomSelection>> onConfirm;
  final VoidCallback onRemove;

  static Future<void> show(
    BuildContext context, {
    required SuggestionOption option,
    required int groupSize,
    required int budgetPkr,
    required int otherSelectedTotal,
    required bool isSelected,
    required ValueChanged<List<RoomSelection>> onConfirm,
    required VoidCallback onRemove,
  }) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => RoomSelectorSheet(
          option: option,
          groupSize: groupSize,
          budgetPkr: budgetPkr,
          otherSelectedTotal: otherSelectedTotal,
          isSelected: isSelected,
          onConfirm: onConfirm,
          onRemove: onRemove,
        ),
      );

  @override
  State<RoomSelectorSheet> createState() => _RoomSelectorSheetState();
}

class _RoomSelectorSheetState extends State<RoomSelectorSheet> {
  /// Room type → quantity chosen.
  late final Map<String, int> _counts = {
    for (final o in widget.option.roomOffers) o.type: 0,
    for (final r in widget.option.selectedRooms) r.type: r.count,
  };

  int get _nights => widget.option.nights;
  bool get _peak => widget.option.peak;

  List<RoomSelection> get _rooms => [
        for (final o in widget.option.roomOffers)
          if ((_counts[o.type] ?? 0) > 0)
            RoomSelection(
              type: o.type,
              count: _counts[o.type]!,
              ratePerNight: o.rateFor(peak: _peak),
              capacity: o.capacity,
            ),
      ];

  void _change(RoomOffer offer, int delta) {
    final next = ((_counts[offer.type] ?? 0) + delta).clamp(0, offer.available);
    setState(() => _counts[offer.type] = next);
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    final total = roomsTotal(rooms, _nights);
    final tripTotal = widget.otherSelectedTotal + total;
    final remaining = widget.budgetPkr - tripTotal;
    final sleeps = roomsCapacity(rooms);
    final maxH = MediaQuery.of(context).size.height * 0.9;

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
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.glassFillStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: ListingPhoto(
                          url: widget.option.imageUrl,
                          icon: widget.option.icon),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(widget.option.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          color: AppColors.textOnDark)),
                  const SizedBox(height: 4),
                  Text(
                    '${widget.option.destination} · $_nights '
                    '${_nights == 1 ? 'night' : 'nights'} · '
                    '${widget.groupSize} '
                    '${widget.groupSize == 1 ? 'guest' : 'guests'}'
                    '${_peak ? ' · peak-season rates' : ''}',
                    style: AppTheme.body,
                  ),
                  const SizedBox(height: 18),
                  const Text('CHOOSE ROOMS', style: AppTheme.label),
                  const SizedBox(height: 10),
                  for (final offer in widget.option.roomOffers)
                    _RoomTypeRow(
                      offer: offer,
                      rate: offer.rateFor(peak: _peak),
                      count: _counts[offer.type] ?? 0,
                      onAdd: () => _change(offer, 1),
                      onRemove: () => _change(offer, -1),
                    ),
                  const SizedBox(height: 8),
                  _Breakdown(
                    rooms: rooms,
                    nights: _nights,
                    total: total,
                    otherSelected: widget.otherSelectedTotal,
                    budget: widget.budgetPkr,
                    remaining: remaining,
                  ),
                  if (rooms.isNotEmpty && sleeps < widget.groupSize) ...[
                    const SizedBox(height: 10),
                    Row(
                      key: const ValueKey('capacity_warning'),
                      children: [
                        const Icon(Icons.info_outline,
                            size: 16, color: AppColors.summitGold),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'These rooms sleep $sleeps of your '
                            '${widget.groupSize} guests.',
                            style: const TextStyle(
                                fontSize: 12.5, color: AppColors.summitGold),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('room_sheet_secondary'),
                      onPressed: () {
                        if (widget.isSelected) widget.onRemove();
                        Navigator.of(context).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: widget.isSelected
                            ? AppColors.danger
                            : AppColors.textMuted,
                        side: BorderSide(
                            color: widget.isSelected
                                ? AppColors.danger
                                : AppColors.glassBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(widget.isSelected ? 'Remove' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      key: const ValueKey('room_sheet_confirm'),
                      onPressed: rooms.isEmpty
                          ? null
                          : () {
                              widget.onConfirm(rooms);
                              Navigator.of(context).pop();
                            },
                      icon: Icon(
                          widget.isSelected
                              ? Icons.check_rounded
                              : Icons.add_rounded,
                          size: 18),
                      label: Text(widget.isSelected
                          ? 'Update Itinerary'
                          : 'Add to Itinerary'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.summitGold,
                        foregroundColor: AppColors.deepNight,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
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

class _RoomTypeRow extends StatelessWidget {
  const _RoomTypeRow({
    required this.offer,
    required this.rate,
    required this.count,
    required this.onAdd,
    required this.onRemove,
  });

  final RoomOffer offer;
  final int rate;
  final int count;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return Container(
      key: ValueKey('room_${offer.type}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: active ? AppColors.summitGold : AppColors.glassBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.bed_outlined, color: AppColors.summitGold, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(offer.type,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5)),
                const SizedBox(height: 3),
                Text('PKR $rate / night',
                    style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.summitGold,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  'Sleeps ${offer.capacity} · ${offer.available} available',
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textFaint),
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('minus_${offer.type}'),
            onPressed: count > 0 ? onRemove : null,
            icon: const Icon(Icons.remove_circle_outline),
            color: AppColors.textOnDark,
          ),
          SizedBox(
            width: 26,
            child: Text('$count',
                key: ValueKey('count_${offer.type}'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            key: ValueKey('plus_${offer.type}'),
            onPressed: count < offer.available ? onAdd : null,
            icon: const Icon(Icons.add_circle_outline),
            color: AppColors.summitGold,
          ),
        ],
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({
    required this.rooms,
    required this.nights,
    required this.total,
    required this.otherSelected,
    required this.budget,
    required this.remaining,
  });

  final List<RoomSelection> rooms;
  final int nights;
  final int total;
  final int otherSelected;
  final int budget;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final over = remaining < 0;
    TextStyle line([Color? c, FontWeight w = FontWeight.w500]) =>
        TextStyle(fontSize: 13, color: c ?? AppColors.textMuted, fontWeight: w);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.glassFillStrong,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: over ? AppColors.danger : AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('COST BREAKDOWN', style: AppTheme.label),
          const SizedBox(height: 10),
          if (rooms.isEmpty)
            Text('Add at least one room to see the cost.', style: line()),
          for (final r in rooms)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${r.type} × ${r.count} × $nights '
                      '${nights == 1 ? 'night' : 'nights'}',
                      key: ValueKey('line_label_${r.type}'),
                      style: line(AppColors.textOnDark),
                    ),
                  ),
                  Text('= ${formatPkr(r.subtotal(nights))}',
                      key: ValueKey('line_total_${r.type}'),
                      style: line(AppColors.textOnDark, FontWeight.w700)),
                ],
              ),
            ),
          const Divider(color: AppColors.glassBorder, height: 18),
          Row(
            children: [
              Expanded(
                  child: Text('Total stay',
                      style: line(AppColors.textOnDark, FontWeight.w700))),
              Text(formatPkr(total),
                  key: const ValueKey('stay_total'),
                  style: line(AppColors.summitGold, FontWeight.w800)
                      .copyWith(fontSize: 16)),
            ],
          ),
          const SizedBox(height: 8),
          if (otherSelected > 0)
            Row(children: [
              Expanded(child: Text('Other trip selections', style: line())),
              Text(formatPkr(otherSelected), style: line()),
            ]),
          Row(children: [
            Expanded(child: Text('Trip budget', style: line())),
            Text(formatPkr(budget), style: line()),
          ]),
          const SizedBox(height: 6),
          Text(
            over
                ? 'Over budget by ${formatPkr(-remaining)}'
                : '${formatPkr(remaining)} of budget remaining',
            key: const ValueKey('budget_status'),
            style: line(
                over ? AppColors.danger : const Color(0xFF4CAF50),
                FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
