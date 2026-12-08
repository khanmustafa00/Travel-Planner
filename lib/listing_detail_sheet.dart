import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';
import 'glass_card.dart';
import 'listing_photo.dart';
import 'listing_type.dart';
import 'mock_data.dart';
import 'photo_upload.dart';
import 'primary_button.dart';
import 'route_timeline.dart';

/// Rich bottom-sheet detail view for a listing.
/// Shows hotel room selector, restaurant menu, or transport routes.
class ListingDetailSheet extends StatefulWidget {
  const ListingDetailSheet({
    super.key,
    required this.listing,
    this.onAddToTrip,
    this.onRemoveFromTrip,
    this.isInTrip = false,
    this.route,
  });

  final MockListing listing;
  final VoidCallback? onAddToTrip;
  final VoidCallback? onRemoveFromTrip;
  final bool isInTrip;

  /// Transport in a saved trip: the route and direction the traveler chose.
  /// Shown as a full stop-by-stop timeline above the provider's routes.
  final RouteLeg? route;

  static Future<void> show(
    BuildContext context,
    MockListing listing, {
    VoidCallback? onAddToTrip,
    VoidCallback? onRemoveFromTrip,
    bool isInTrip = false,
    RouteLeg? route,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ListingDetailSheet(
        listing: listing,
        onAddToTrip: onAddToTrip,
        onRemoveFromTrip: onRemoveFromTrip,
        isInTrip: isInTrip,
        route: route,
      ),
    );
  }

  @override
  State<ListingDetailSheet> createState() => _ListingDetailSheetState();
}

class _ListingDetailSheetState extends State<ListingDetailSheet> {
  Future<void> _openAdminEdit() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.midnight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AdminEditSheet(listing: widget.listing),
    );
    if ((changed ?? false) && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      height: mq.size.height * 0.88,
      decoration: const BoxDecoration(
        color: AppColors.midnight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          _Header(listing: widget.listing),
          // Body
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + mq.viewInsets.bottom),
              child: widget.listing.isGuesthouse
                  ? _HotelBody(listing: widget.listing)
                  : widget.listing.isRestaurant
                      ? _RestaurantBody(listing: widget.listing)
                      : _TransportBody(
                          listing: widget.listing, route: widget.route),
            ),
          ),
          // Bottom action bar
          _ActionBar(
            listing: widget.listing,
            isInTrip: widget.isInTrip,
            onAddToTrip: widget.onAddToTrip,
            onRemoveFromTrip: widget.onRemoveFromTrip,
            onEdit: MockStore.isAdminSession ? _openAdminEdit : null,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatefulWidget {
  const _Header({required this.listing});
  final MockListing listing;

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  late final PageController _pageCtrl;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _prev() {
    if (_page > 0) {
      _pageCtrl.previousPage(
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
  }

  void _next() {
    final images = widget.listing.galleryImages;
    if (_page < images.length - 1) {
      _pageCtrl.nextPage(
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final dest = listing.destination;
    final color = MockStore.destinationColor(dest);
    final images = listing.galleryImages;

    return SizedBox(
      height: 230,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── Photo carousel: uploaded photos only ─────────────
          if (images.isEmpty)
            ListingPhoto(
                url: null, icon: listing.icon, color: color, iconSize: 60)
          else
            PageView.builder(
              controller: _pageCtrl,
              itemCount: images.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => ListingPhoto(
                  url: images[i],
                  icon: listing.icon,
                  color: color,
                  iconSize: 60),
            ),

          // ── Bottom gradient ──────────────────────────────────
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withAlpha(200)],
                  stops: const [0.4, 1.0],
                ),
              ),
            ),
          ),

          // ── Prev / Next arrows + counter (only with 2+ photos) ─
          if (images.length > 1) Positioned(
            left: 10,
            top: 0,
            bottom: 0,
            child: Center(
              child: _NavArrow(
                icon: Icons.chevron_left_rounded,
                onTap: _prev,
                enabled: _page > 0,
              ),
            ),
          ),
          if (images.length > 1) Positioned(
            right: 10,
            top: 0,
            bottom: 0,
            child: Center(
              child: _NavArrow(
                icon: Icons.chevron_right_rounded,
                onTap: _next,
                enabled: _page < images.length - 1,
              ),
            ),
          ),

          // ── Page counter (top-right) ─────────────────────────
          if (images.length > 1) Positioned(
            top: 12,
            right: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_page + 1} / ${images.length}',
                style: const TextStyle(
                    fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
          ),

          // ── Type + location badges (top-left) ────────────────
          Positioned(
            top: 12,
            left: 14,
            child: Row(
              children: [
                _Badge(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(listing.icon, size: 12, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        listing.isGuesthouse
                            ? 'Hotel'
                            : listing.isRestaurant
                                ? 'Restaurant'
                                : 'Transport',
                        style: const TextStyle(
                            fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _Badge(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_outlined, size: 12, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(dest,
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Name + area (bottom) ─────────────────────────────
          Positioned(
            left: 20,
            right: 60,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  listing.businessName,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800,
                      color: Colors.white, height: 1.2,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black54)]),
                ),
                if (listing.details['area'] != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    listing.details['area'] as String,
                    style: const TextStyle(fontSize: 13, color: Colors.white70,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),

          // ── Dot indicators ───────────────────────────────────
          Positioned(
            bottom: 10,
            right: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                images.length,
                (i) => Container(
                  margin: const EdgeInsets.only(left: 4),
                  width: i == _page ? 12 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.summitGold : Colors.white38,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, required this.onTap, required this.enabled});
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        opacity: enabled ? 1.0 : 0.3,
        duration: const Duration(milliseconds: 200),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.black54,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}

// ── Hotel body ──────────────────────────────────────────────────────────────

class _HotelBody extends StatelessWidget {
  const _HotelBody({required this.listing});

  final MockListing listing;

  @override
  Widget build(BuildContext context) {
    final desc = listing.details['description'] as String? ?? '';
    final amenities = listing.amenities;
    final rooms = listing.details['rooms'] as List<dynamic>? ?? [];
    final phone = listing.details['phone'] as String? ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (desc.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(desc,
              style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                  height: 1.6)),
          const SizedBox(height: 16),
        ],
        if (amenities.isNotEmpty) ...[
          const Text('AMENITIES', style: AppTheme.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: amenities
                .map((a) => _Chip(label: a, icon: Icons.check_circle_outline))
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
        const Text('AVAILABLE ROOMS', style: AppTheme.label),
        const SizedBox(height: 10),
        for (final r in rooms)
          _RoomInfoRow(room: r as Map<String, dynamic>),
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 20),
          _ContactRow(phone: phone),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class _RoomInfoRow extends StatelessWidget {
  const _RoomInfoRow({required this.room});
  final Map<String, dynamic> room;

  @override
  Widget build(BuildContext context) {
    final type = room['type'] as String? ?? '';
    final capacity = (room['capacity'] as num?)?.toInt() ?? 1;
    final available = (room['rooms'] as num?)?.toInt() ?? 1;
    final offPrice = room['offSeason'] as String? ?? '';
    final peakPrice = room['peak'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.glassFillStrong,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.bed_outlined,
                size: 20, color: AppColors.summitGold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.person_outline,
                        size: 13, color: AppColors.textFaint),
                    const SizedBox(width: 3),
                    Text('$capacity guest${capacity > 1 ? 's' : ''} per room',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textFaint)),
                    const SizedBox(width: 10),
                    const Icon(Icons.meeting_room_outlined,
                        size: 13, color: AppColors.textFaint),
                    const SizedBox(width: 3),
                    Text('$available available',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textFaint)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('PKR $offPrice / night',
                        style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.summitGold,
                            fontWeight: FontWeight.w700)),
                    if (peakPrice.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text('Peak: PKR $peakPrice',
                          style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textFaint)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Restaurant body ─────────────────────────────────────────────────────────

class _RestaurantBody extends StatelessWidget {
  const _RestaurantBody({required this.listing});
  final MockListing listing;

  @override
  Widget build(BuildContext context) {
    final desc = listing.details['description'] as String? ?? '';
    final amenities = listing.amenities;
    final phone = listing.details['phone'] as String? ?? '';
    final rawRange = listing.details['priceRange'] as String?;
    final priceRange = normalizePriceRange(rawRange) ?? rawRange ?? '';
    final cuisine = listing.details['cuisine'] as String? ?? '';
    final menuItems = listing.menuItems;

    // Group by category
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final item in menuItems) {
      final cat = item['category'] as String? ?? 'Other';
      grouped.putIfAbsent(cat, () => []).add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cuisine.isNotEmpty || priceRange.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [
            if (cuisine.isNotEmpty)
              _Chip(label: cuisine, icon: Icons.restaurant_menu_outlined),
            if (priceRange.isNotEmpty) ...[
              const SizedBox(width: 8),
              _Chip(label: priceRange, icon: Icons.payments_outlined),
            ],
          ]),
          const SizedBox(height: 12),
        ],
        if (desc.isNotEmpty) ...[
          Text(desc,
              style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                  height: 1.6)),
          const SizedBox(height: 16),
        ],
        if (amenities.isNotEmpty) ...[
          const Text('FEATURES', style: AppTheme.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: amenities
                .map((a) => _Chip(label: a, icon: Icons.check_circle_outline))
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
        if (grouped.isNotEmpty) ...[
          const Text('MENU', style: AppTheme.label),
          const SizedBox(height: 10),
          for (final cat in grouped.keys) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 4),
              child: Text(
                cat.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.summitGold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            for (final item in grouped[cat]!)
              _MenuItemRow(item: item),
          ],
        ],
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 20),
          _ContactRow(phone: phone),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class _MenuItemRow extends StatelessWidget {
  const _MenuItemRow({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final name = item['name'] as String? ?? '';
    final desc = item['description'] as String? ?? '';
    final price = item['price'];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5)),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(desc,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textFaint, height: 1.4)),
                ],
              ],
            ),
          ),
          if (price != null) ...[
            const SizedBox(width: 10),
            Text(
              'PKR $price',
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.summitGold),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Transport body ──────────────────────────────────────────────────────────

class _TransportBody extends StatelessWidget {
  const _TransportBody({required this.listing, this.route});
  final MockListing listing;
  final RouteLeg? route;

  @override
  Widget build(BuildContext context) {
    final svcType = listing.details['serviceType'] as String? ?? '';
    final phone = listing.details['phone'] as String? ?? '';
    final amenities = listing.amenities;
    final vehicles = listing.details['vehicles'] as List<dynamic>? ?? [];
    final routes = listing.details['routes'] as List<dynamic>? ?? [];

    final leg = route;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (svcType.isNotEmpty) ...[
          const SizedBox(height: 8),
          _Chip(label: svcType, icon: Icons.directions_car_outlined),
          const SizedBox(height: 16),
        ],
        if (leg != null) ...[
          const Text('YOUR ROUTE', style: AppTheme.label),
          const SizedBox(height: 6),
          RouteTimeline(leg: leg),
          const SizedBox(height: 20),
        ],
        if (amenities.isNotEmpty) ...[
          const Text('FEATURES', style: AppTheme.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: amenities
                .map((a) => _Chip(label: a, icon: Icons.check_circle_outline))
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
        if (vehicles.isNotEmpty) ...[
          const Text('AVAILABLE VEHICLES', style: AppTheme.label),
          const SizedBox(height: 10),
          for (final v in vehicles)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.glassFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.directions_car_outlined,
                      size: 18, color: AppColors.textFaint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(v['name'] as String? ?? '',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13.5)),
                  ),
                  Text(
                    '${v['capacity']} seats × ${v['quantity']}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textFaint),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
        ],
        if (routes.isNotEmpty) ...[
          const Text('ROUTES & PRICING', style: AppTheme.label),
          const SizedBox(height: 4),
          const Text('Every route runs in both directions.',
              style: TextStyle(fontSize: 12, color: AppColors.textFaint)),
          const SizedBox(height: 10),
          for (final r in routes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.glassFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(r['from'] as String? ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5)),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(Icons.arrow_forward_rounded,
                                  size: 14,
                                  color: AppColors.textFaint),
                            ),
                            Text(r['to'] as String? ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5)),
                          ],
                        ),
                        if (r is Map &&
                            TransportRoute.fromJson(r).stops.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'via ${TransportRoute.fromJson(r).stops.join(' → ')}',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.textMuted),
                            ),
                          ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(r['basis'] as String? ?? '',
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textFaint)),
                            if ((r['duration'] as String? ?? '').isNotEmpty) ...[
                              const Text(' · ',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textFaint)),
                              Text('~${r['duration']}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textFaint)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'PKR ${r['price']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.summitGold,
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 20),
          _ContactRow(phone: phone),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

// ── Shared widgets ───────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.textFaint),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
                fontSize: 12,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.phone});
  final String phone;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.phone_outlined, size: 18, color: AppColors.summitGold),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('CONTACT',
                  style: TextStyle(
                      fontSize: 10,
                      color: AppColors.textFaint,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8)),
              Text(phone,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textOnDark)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.listing,
    required this.isInTrip,
    this.onAddToTrip,
    this.onRemoveFromTrip,
    this.onEdit,
  });

  final MockListing listing;
  final bool isInTrip;
  final VoidCallback? onAddToTrip;
  final VoidCallback? onRemoveFromTrip;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + mq.padding.bottom),
      decoration: const BoxDecoration(
        color: AppColors.deepNight,
        border: Border(top: BorderSide(color: AppColors.glassBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.icon(
                  onPressed: isInTrip ? onRemoveFromTrip : onAddToTrip,
                  icon: Icon(
                    isInTrip
                        ? Icons.bookmark_remove_outlined
                        : Icons.bookmark_add_outlined,
                    size: 18,
                  ),
                  label: Text(isInTrip ? 'Remove from Trip' : 'Add to Trip'),
                  style: FilledButton.styleFrom(
                    backgroundColor: isInTrip
                        ? AppColors.glassFillStrong
                        : AppColors.summitGold,
                    foregroundColor:
                        isInTrip ? AppColors.textMuted : AppColors.deepNight,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _openMaps(listing),
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Open in Google Maps'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textMuted,
                    side: const BorderSide(color: AppColors.glassBorder),
                    minimumSize: const Size.fromHeight(40),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                ),
                if (onEdit != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit Listing (Admin)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.summitGold,
                      side: const BorderSide(color: AppColors.summitGold),
                      minimumSize: const Size.fromHeight(40),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _openMaps(MockListing listing) async {
    final savedUrl = listing.details['mapUrl'] as String?;
    final Uri uri;
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      uri = Uri.parse(savedUrl.trim());
    } else {
      final query = Uri.encodeComponent(
          '${listing.businessName} ${listing.destination} Pakistan');
      uri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$query');
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

}

// ── Admin comprehensive edit sheet ──────────────────────────────────────────

class _AdminEditSheet extends StatefulWidget {
  const _AdminEditSheet({required this.listing});
  final MockListing listing;

  @override
  State<_AdminEditSheet> createState() => _AdminEditSheetState();
}

class _AdminEditSheetState extends State<_AdminEditSheet> {
  bool _uploading = false;

  // Core fields
  late final TextEditingController _name;
  late final TextEditingController _dest;
  late final TextEditingController _area;
  late final TextEditingController _desc;
  late final TextEditingController _phone;
  late final TextEditingController _mapUrl;

  // Gallery photos
  late List<String> _photos;
  final _newPhotoCtrl = TextEditingController();

  // Type-specific: rooms (guesthouse)
  late List<Map<String, dynamic>> _rooms;
  bool _addingRoom = false;
  final _roomTypeCtrl = TextEditingController();
  final _roomCapCtrl = TextEditingController();
  final _roomCountCtrl = TextEditingController();
  final _roomOffCtrl = TextEditingController();
  final _roomPeakCtrl = TextEditingController();

  // Type-specific: vehicles (transport)
  late List<Map<String, dynamic>> _vehicles;
  bool _addingVehicle = false;
  final _vNameCtrl = TextEditingController();
  final _vCapCtrl = TextEditingController();
  final _vQtyCtrl = TextEditingController();

  // Type-specific: routes (transport)
  late List<Map<String, dynamic>> _routes;
  bool _addingRoute = false;
  final _rFromCtrl = TextEditingController();
  final _rToCtrl = TextEditingController();
  final _rPriceCtrl = TextEditingController();
  final _rBasisCtrl = TextEditingController();
  final _rDurCtrl = TextEditingController();

  // Type-specific: menu items (restaurant)
  late List<Map<String, dynamic>> _menuItems;
  bool _addingMenu = false;
  final _mNameCtrl = TextEditingController();
  final _mDescCtrl = TextEditingController();
  final _mPriceCtrl = TextEditingController();
  final _mCatCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final d = widget.listing.details;
    final l = widget.listing;
    _name = TextEditingController(text: l.businessName);
    _dest = TextEditingController(text: l.destination);
    _area = TextEditingController(text: (d['area'] as String?) ?? '');
    _desc = TextEditingController(text: (d['description'] as String?) ?? '');
    _phone = TextEditingController(text: (d['phone'] as String?) ?? '');
    _mapUrl = TextEditingController(text: (d['mapUrl'] as String?) ?? '');
    _photos = List<String>.from(l.galleryImages);
    _rooms = l.isGuesthouse
        ? (d['rooms'] as List<dynamic>? ?? [])
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList()
        : [];
    if (l.type == 'transport') {
      _vehicles = (d['vehicles'] as List<dynamic>? ?? [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      _routes = (d['routes'] as List<dynamic>? ?? [])
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
    } else {
      _vehicles = [];
      _routes = [];
    }
    _menuItems = l.isRestaurant
        ? (d['menu'] as List<dynamic>? ?? [])
            .map((m) => Map<String, dynamic>.from(m as Map))
            .toList()
        : [];
  }

  @override
  void dispose() {
    for (final c in [
      _name, _dest, _area, _desc, _phone, _mapUrl, _newPhotoCtrl,
      _roomTypeCtrl, _roomCapCtrl, _roomCountCtrl, _roomOffCtrl, _roomPeakCtrl,
      _vNameCtrl, _vCapCtrl, _vQtyCtrl,
      _rFromCtrl, _rToCtrl, _rPriceCtrl, _rBasisCtrl, _rDurCtrl,
      _mNameCtrl, _mDescCtrl, _mPriceCtrl, _mCatCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Every listing needs at least one photo'),
      ));
      return;
    }
    final l = widget.listing;
    final d = l.details;
    if (_name.text.trim().isNotEmpty) l.businessName = _name.text.trim();
    if (_dest.text.trim().isNotEmpty) l.destination = _dest.text.trim();
    d['area'] = _area.text.trim();
    d['description'] = _desc.text.trim();
    d['phone'] = _phone.text.trim();
    d['mapUrl'] = _mapUrl.text.trim();
    // _photos came from galleryImages, which puts the cover first.
    d['photos'] = _photos;
    d['coverPhoto'] = 0;
    if (l.isGuesthouse) d['rooms'] = _rooms;
    if (l.type == 'transport') {
      d['vehicles'] = _vehicles;
      d['routes'] = _routes;
      d['operatorName'] = l.businessName;
      d['baseLocation'] = _area.text.trim();
    }
    if (l.isRestaurant) d['menu'] = _menuItems;
    try {
      await MockStore.updateListing(l);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red.shade900,
          duration: const Duration(seconds: 8),
          content: Text('Supabase error: $e'),
        ));
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        hintStyle: const TextStyle(color: AppColors.textFaint, fontSize: 13),
        filled: true,
        fillColor: AppColors.glassFill,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.glassBorder)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.glassBorder)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.summitGold)),
      );

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text, style: AppTheme.label),
      );

  Widget _field(TextEditingController c, String label,
          {String? hint, int maxLines = 1, TextInputType? keyboard}) =>
      TextField(
        controller: c,
        maxLines: maxLines,
        keyboardType: keyboard,
        style: const TextStyle(color: AppColors.textOnDark),
        decoration: _dec(label, hint: hint),
      );

  // ── Photos section ──
  Widget _buildPhotos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('GALLERY PHOTOS'),
        // Photo thumbnails grid
        if (_photos.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.0,
            ),
            itemCount: _photos.length,
            itemBuilder: (_, i) => Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    _photos[i],
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      decoration: BoxDecoration(
                        color: AppColors.glassFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: const Icon(Icons.broken_image_outlined,
                          size: 28, color: AppColors.textFaint),
                    ),
                    loadingBuilder: (_, child, prog) => prog == null
                        ? child
                        : Container(
                            decoration: BoxDecoration(
                              color: AppColors.glassFill,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.summitGold),
                              ),
                            ),
                          ),
                  ),
                ),
                // Remove button overlay
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => setState(() => _photos.removeAt(i)),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded,
                          size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        // Upload from gallery
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _uploading
                ? null
                : () async {
                    setState(() => _uploading = true);
                    try {
                      final url = await pickAndUploadPhoto(widget.listing.id);
                      if (url != null && mounted) {
                        setState(() => _photos.add(url));
                      }
                    } catch (_) {
                      // fall through — user can still paste a URL below
                    } finally {
                      if (mounted) setState(() => _uploading = false);
                    }
                  },
            icon: _uploading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppColors.deepNight),
                  )
                : const Icon(Icons.add_photo_alternate_rounded, size: 18),
            label: Text(_uploading ? 'Uploading…' : 'Upload Photo from Gallery'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.summitGold,
              foregroundColor: AppColors.deepNight,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Paste URL fallback
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newPhotoCtrl,
                style: const TextStyle(color: AppColors.textOnDark, fontSize: 13),
                decoration: _dec('Or paste a photo URL', hint: 'https://...'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                final url = _newPhotoCtrl.text.trim();
                if (url.isNotEmpty) {
                  setState(() {
                    _photos.add(url);
                    _newPhotoCtrl.clear();
                  });
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.summitGold,
                side: const BorderSide(color: AppColors.summitGold),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
              child: const Icon(Icons.add_rounded, size: 20),
            ),
          ],
        ),
      ],
    );
  }

  // ── Rooms section (guesthouse) ──
  Widget _buildRooms() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('ROOMS'),
        for (int i = 0; i < _rooms.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.glassFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.bed_outlined, size: 16, color: AppColors.summitGold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_rooms[i]['type']} · '
                    '${_rooms[i]['capacity']} guests · '
                    'PKR ${_rooms[i]['offSeason']}',
                    style: const TextStyle(fontSize: 13, color: AppColors.textOnDark),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _rooms.removeAt(i)),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                ),
              ],
            ),
          ),
        ],
        if (_addingRoom) ...[
          _field(_roomTypeCtrl, 'Room Type', hint: 'e.g. Single, Double, Family'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _field(_roomCapCtrl, 'Capacity', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: _field(_roomCountCtrl, 'Available Rooms', keyboard: TextInputType.number)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _field(_roomOffCtrl, 'Off-Season Price (PKR)', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: _field(_roomPeakCtrl, 'Peak Price (PKR)', keyboard: TextInputType.number)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  if (_roomTypeCtrl.text.trim().isNotEmpty) {
                    setState(() {
                      _rooms.add({
                        'type': _roomTypeCtrl.text.trim(),
                        'capacity': int.tryParse(_roomCapCtrl.text) ?? 2,
                        'rooms': int.tryParse(_roomCountCtrl.text) ?? 1,
                        'offSeason': _roomOffCtrl.text.trim(),
                        'peak': _roomPeakCtrl.text.trim(),
                      });
                      for (final c in [_roomTypeCtrl, _roomCapCtrl, _roomCountCtrl, _roomOffCtrl, _roomPeakCtrl]) {
                        c.clear();
                      }
                      _addingRoom = false;
                    });
                  }
                },
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.summitGold,
                    side: const BorderSide(color: AppColors.summitGold)),
                child: const Text('Add Room'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _addingRoom = false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
            ),
          ]),
        ] else
          OutlinedButton.icon(
            onPressed: () => setState(() => _addingRoom = true),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Room'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              side: const BorderSide(color: AppColors.glassBorderBright),
              minimumSize: const Size(double.infinity, 36),
            ),
          ),
      ],
    );
  }

  // ── Vehicles section (transport) ──
  Widget _buildVehicles() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('VEHICLES'),
        for (int i = 0; i < _vehicles.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.glassFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.directions_car_outlined, size: 16, color: AppColors.textFaint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_vehicles[i]['name']} · '
                    '${_vehicles[i]['capacity']} seats × ${_vehicles[i]['quantity']}',
                    style: const TextStyle(fontSize: 13, color: AppColors.textOnDark),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _vehicles.removeAt(i)),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                ),
              ],
            ),
          ),
        ],
        if (_addingVehicle) ...[
          _field(_vNameCtrl, 'Vehicle Name', hint: 'e.g. Land Cruiser'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _field(_vCapCtrl, 'Seat Capacity', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: _field(_vQtyCtrl, 'Quantity', keyboard: TextInputType.number)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  if (_vNameCtrl.text.trim().isNotEmpty) {
                    setState(() {
                      _vehicles.add({
                        'name': _vNameCtrl.text.trim(),
                        'capacity': int.tryParse(_vCapCtrl.text) ?? 4,
                        'quantity': int.tryParse(_vQtyCtrl.text) ?? 1,
                      });
                      for (final c in [_vNameCtrl, _vCapCtrl, _vQtyCtrl]) { c.clear(); }
                      _addingVehicle = false;
                    });
                  }
                },
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.summitGold,
                    side: const BorderSide(color: AppColors.summitGold)),
                child: const Text('Add Vehicle'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _addingVehicle = false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
            ),
          ]),
        ] else
          OutlinedButton.icon(
            onPressed: () => setState(() => _addingVehicle = true),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Vehicle'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              side: const BorderSide(color: AppColors.glassBorderBright),
              minimumSize: const Size(double.infinity, 36),
            ),
          ),
      ],
    );
  }

  // ── Routes section (transport) ──
  Widget _buildRoutes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('ROUTES & PRICING'),
        for (int i = 0; i < _routes.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.glassFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_routes[i]['from']} → ${_routes[i]['to']} · PKR ${_routes[i]['price']}',
                    style: const TextStyle(fontSize: 13, color: AppColors.textOnDark),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _routes.removeAt(i)),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                ),
              ],
            ),
          ),
        ],
        if (_addingRoute) ...[
          Row(children: [
            Expanded(child: _field(_rFromCtrl, 'From', hint: 'e.g. Islamabad')),
            const SizedBox(width: 8),
            Expanded(child: _field(_rToCtrl, 'To', hint: 'e.g. Hunza')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _field(_rPriceCtrl, 'Price (PKR)', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: _field(_rDurCtrl, 'Duration', hint: 'e.g. 8 hours')),
          ]),
          const SizedBox(height: 8),
          _field(_rBasisCtrl, 'Basis', hint: 'e.g. Per person, Per vehicle'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  if (_rFromCtrl.text.trim().isNotEmpty && _rToCtrl.text.trim().isNotEmpty) {
                    setState(() {
                      _routes.add({
                        'from': _rFromCtrl.text.trim(),
                        'to': _rToCtrl.text.trim(),
                        'price': _rPriceCtrl.text.trim(),
                        'basis': _rBasisCtrl.text.trim(),
                        'duration': _rDurCtrl.text.trim(),
                      });
                      for (final c in [_rFromCtrl, _rToCtrl, _rPriceCtrl, _rBasisCtrl, _rDurCtrl]) { c.clear(); }
                      _addingRoute = false;
                    });
                  }
                },
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.summitGold,
                    side: const BorderSide(color: AppColors.summitGold)),
                child: const Text('Add Route'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _addingRoute = false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
            ),
          ]),
        ] else
          OutlinedButton.icon(
            onPressed: () => setState(() => _addingRoute = true),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Route'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              side: const BorderSide(color: AppColors.glassBorderBright),
              minimumSize: const Size(double.infinity, 36),
            ),
          ),
      ],
    );
  }

  // ── Menu items section (restaurant) ──
  Widget _buildMenu() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('MENU ITEMS'),
        for (int i = 0; i < _menuItems.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.glassFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_menuItems[i]['name']} · PKR ${_menuItems[i]['price']}',
                    style: const TextStyle(fontSize: 13, color: AppColors.textOnDark),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _menuItems.removeAt(i)),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                ),
              ],
            ),
          ),
        ],
        if (_addingMenu) ...[
          _field(_mNameCtrl, 'Item Name', hint: 'e.g. Karahi'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _field(_mCatCtrl, 'Category', hint: 'e.g. Main Course')),
            const SizedBox(width: 8),
            Expanded(child: _field(_mPriceCtrl, 'Price (PKR)', keyboard: TextInputType.number)),
          ]),
          const SizedBox(height: 8),
          _field(_mDescCtrl, 'Description (optional)'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  if (_mNameCtrl.text.trim().isNotEmpty) {
                    setState(() {
                      _menuItems.add({
                        'name': _mNameCtrl.text.trim(),
                        'category': _mCatCtrl.text.trim().isEmpty ? 'Other' : _mCatCtrl.text.trim(),
                        'price': _mPriceCtrl.text.trim(),
                        'description': _mDescCtrl.text.trim(),
                      });
                      for (final c in [_mNameCtrl, _mCatCtrl, _mPriceCtrl, _mDescCtrl]) { c.clear(); }
                      _addingMenu = false;
                    });
                  }
                },
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.summitGold,
                    side: const BorderSide(color: AppColors.summitGold)),
                child: const Text('Add Item'),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _addingMenu = false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
            ),
          ]),
        ] else
          OutlinedButton.icon(
            onPressed: () => setState(() => _addingMenu = true),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Menu Item'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              side: const BorderSide(color: AppColors.glassBorderBright),
              minimumSize: const Size(double.infinity, 36),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.listing;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.glassBorder,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('EDIT LISTING', style: AppTheme.label),
                        Text(l.businessName,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.summitGold.withAlpha(30),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.summitGold),
                    ),
                    child: const Text('ADMIN',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.summitGold)),
                  ),
                ],
              ),
            ),
            const Divider(color: AppColors.glassBorder, height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Core fields ──
                    _sectionLabel('BASIC INFO'),
                    _field(_name, 'Listing / Business Name'),
                    const SizedBox(height: 10),
                    _field(_dest, 'Destination', hint: 'e.g. Hunza, Fairy Meadows'),
                    const SizedBox(height: 10),
                    _field(_area, l.type == 'transport' ? 'Base Location' : 'Area / Locality'),
                    const SizedBox(height: 10),
                    _field(_desc, 'Description', maxLines: 3),
                    const SizedBox(height: 10),
                    _field(_phone, 'Phone Number', keyboard: TextInputType.phone),
                    const SizedBox(height: 10),
                    _field(_mapUrl, 'Google Maps URL (optional)',
                        hint: 'https://maps.google.com/...'),

                    // ── Photos ──
                    _buildPhotos(),

                    // ── Type-specific ──
                    if (l.isGuesthouse) _buildRooms(),
                    if (l.type == 'transport') ...[
                      _buildVehicles(),
                      _buildRoutes(),
                    ],
                    if (l.isRestaurant) _buildMenu(),

                    const SizedBox(height: 20),
                    PrimaryButton(
                      label: 'Save Changes',
                      icon: Icons.check_rounded,
                      onPressed: _save,
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel',
                            style: TextStyle(color: AppColors.textMuted)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
