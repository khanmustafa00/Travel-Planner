import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';
import 'auth_landing_screen.dart';
import 'glass_card.dart';
import 'listing_photo.dart';
import 'listing_detail_sheet.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';

// ─────────────────────────────────────────────
// Admin root shell
// ─────────────────────────────────────────────

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _tab = 0;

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
                _buildHeader(),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      const _ReviewTab(),
                      const _ClosuresTab(),
                      const _ReportsTab(),
                      _AdminAccountTab(onTabSelected: (i) => setState(() => _tab = i)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.midnight.withAlpha(230),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.rate_review_outlined),
              selectedIcon: Icon(Icons.rate_review_rounded),
              label: 'Review'),
          NavigationDestination(
              icon: Icon(Icons.warning_amber_outlined),
              selectedIcon: Icon(Icons.warning_amber_rounded),
              label: 'Closures'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart_rounded),
              label: 'Reports'),
          NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              selectedIcon: Icon(Icons.manage_accounts_rounded),
              label: 'Account'),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final pending = MockStore.pendingCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.summitGold,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.admin_panel_settings_rounded,
                color: AppColors.deepNight, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ADMIN CONSOLE', style: AppTheme.label),
                const Text('Travel Planner', style: AppTheme.title),
              ],
            ),
          ),
          if (pending > 0)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.summitGold,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('$pending pending',
                  style: const TextStyle(
                      color: AppColors.deepNight,
                      fontWeight: FontWeight.w700,
                      fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Tab 1 — Listing review
// ─────────────────────────────────────────────

class _ReviewTab extends StatefulWidget {
  const _ReviewTab();

  @override
  State<_ReviewTab> createState() => _ReviewTabState();
}

class _ReviewTabState extends State<_ReviewTab>
    with SingleTickerProviderStateMixin {
  late final TabController _typeCtrl;
  String _statusFilter = 'all';

  static const _types = ['guesthouse', 'transport', 'restaurant'];

  @override
  void initState() {
    super.initState();
    _typeCtrl = TabController(length: 3, vsync: this);
    _typeCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typeCtrl.dispose();
    super.dispose();
  }

  List<MockListing> _visible(String type) {
    return MockStore.listings.where((l) {
      if (l.type != type) return false;
      if (_statusFilter == 'all') return true;
      return l.status == _statusFilter;
    }).toList();
  }

  List<DestinationRequest> get _pendingDestRequests =>
      MockStore.destinationRequests.where((r) => r.status == 'pending').toList();

  void _showDbError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: Colors.red.shade900,
      duration: const Duration(seconds: 8),
      content: Text('Supabase error: $e'),
    ));
  }

  Future<void> _approveDestRequest(DestinationRequest req) async {
    try {
      await MockStore.approveDestinationRequest(req.id);
    } catch (e) {
      _showDbError(e);
      return;
    } finally {
      if (mounted) setState(() {});
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: AppColors.midnight,
        content: Text('"${req.name}" approved and added to destinations.'),
      ));
    }
  }

  Future<void> _rejectDestRequest(DestinationRequest req) async {
    try {
      await MockStore.rejectDestinationRequest(req.id);
    } catch (e) {
      _showDbError(e);
    } finally {
      if (mounted) setState(() {});
    }
  }

  Future<void> _approve(MockListing listing) async {
    setState(() {
      listing.status = 'approved';
      listing.rejectionReason = null;
    });
    try {
      await MockStore.updateListing(listing);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: AppColors.midnight,
          content: Text('${listing.businessName} approved.'),
        ));
      }
    } catch (e) {
      _showDbError(e);
    }
  }

  Future<void> _reject(MockListing listing) async {
    final controller = TextEditingController();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.midnight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _RejectSheet(
        listingName: listing.businessName,
        controller: controller,
      ),
    );
    if (reason != null && reason.isNotEmpty && mounted) {
      setState(() {
        listing.status = 'rejected';
        listing.rejectionReason = reason;
      });
      try {
        await MockStore.updateListing(listing);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: AppColors.midnight,
            content: Text('${listing.businessName} rejected.'),
          ));
        }
      } catch (e) {
        _showDbError(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Status filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Row(
            children: [
              for (final f in ['all', 'pending', 'approved', 'rejected'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_statusLabel(f)),
                    selected: _statusFilter == f,
                    onSelected: (_) => setState(() => _statusFilter = f),
                    selectedColor: AppColors.summitGold,
                    backgroundColor: AppColors.glassFill,
                    labelStyle: TextStyle(
                      color: _statusFilter == f
                          ? AppColors.deepNight
                          : AppColors.textOnDark,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(
                      color: _statusFilter == f
                          ? AppColors.summitGold
                          : AppColors.glassBorder,
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Destination requests
        if (_pendingDestRequests.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                const Icon(Icons.add_location_alt_outlined,
                    size: 15, color: AppColors.summitGold),
                const SizedBox(width: 6),
                Text('New Destination Requests (${_pendingDestRequests.length})',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.summitGold)),
              ],
            ),
          ),
          SizedBox(
            height: 90,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              itemCount: _pendingDestRequests.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final req = _pendingDestRequests[i];
                return Container(
                  width: 220,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.glassFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(req.name,
                          style: const TextStyle(
                              color: AppColors.textOnDark,
                              fontWeight: FontWeight.w700,
                              fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text('by ${req.requestedBy}',
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _approveDestRequest(req),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.summitGold,
                                foregroundColor: AppColors.deepNight,
                                minimumSize: const Size(0, 28),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                textStyle: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              child: const Text('Approve'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _rejectDestRequest(req),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textMuted,
                                minimumSize: const Size(0, 28),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                side: const BorderSide(color: AppColors.glassBorder),
                                textStyle: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              child: const Text('Reject'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        // Type tabs
        TabBar(
          controller: _typeCtrl,
          indicatorColor: AppColors.summitGold,
          labelColor: AppColors.summitGold,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: [
            Tab(text: 'Hotels (${_visible('guesthouse').length})'),
            Tab(text: 'Transport (${_visible('transport').length})'),
            Tab(text: 'Food (${_visible('restaurant').length})'),
          ],
        ),
        // Type tab views
        Expanded(
          child: TabBarView(
            controller: _typeCtrl,
            children: _types.map((type) {
              final items = _visible(type);
              if (items.isEmpty) {
                final anyOfType =
                    MockStore.listings.any((l) => l.type == type);
                return Center(
                  child: Text(
                      anyOfType
                          ? 'No $type listings match this filter.'
                          : 'No $type listings submitted yet.',
                      style: AppTheme.body),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final l = items[i];
                  return _ListingCard(
                    listing: l,
                    onApprove: l.status == 'pending' ? () => _approve(l) : null,
                    onReject: l.status != 'rejected' ? () => _reject(l) : null,
                  );
                },
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  String _statusLabel(String f) {
    if (f == 'all') return 'All (${MockStore.listings.length})';
    final count = MockStore.listings.where((l) => l.status == f).length;
    return '${f[0].toUpperCase()}${f.substring(1)} ($count)';
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.listing,
    required this.onApprove,
    required this.onReject,
  });

  final MockListing listing;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final dest = listing.destination;
    final color = MockStore.destinationColor(dest);

    return GestureDetector(
      onTap: () => ListingDetailSheet.show(context, listing),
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
            // Coloured photo header
            SizedBox(
              height: 110,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingPhoto(
                      url: listing.imageUrl, icon: listing.icon, color: color),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color.withAlpha(180), color.withAlpha(80)],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(dest,
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700)),
                        ),
                        const Spacer(),
                        _StatusBadge(status: listing.status),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Info section
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(listing.icon, size: 16, color: AppColors.summitGold),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(listing.businessName,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${listing.destination} · '
                    '${listing.isGuesthouse ? 'Guesthouse' : listing.isRestaurant ? 'Restaurant' : 'Transport'}',
                    style: AppTheme.body),
                  Text('Provider: ${listing.providerId}',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textFaint)),
                  if (listing.rejectionReason != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x1AE57373),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x55E57373)),
                      ),
                      child: Text(
                        'Rejection: ${listing.rejectionReason}',
                        style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.danger,
                            height: 1.4),
                      ),
                    ),
                  ],
                  if (onApprove != null || onReject != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (onApprove != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: onApprove,
                              icon: const Icon(Icons.check_circle_outline,
                                  size: 16),
                              label: const Text('Approve'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF4CAF50),
                                side: const BorderSide(
                                    color: Color(0xFF4CAF50)),
                              ),
                            ),
                          ),
                        if (onApprove != null && onReject != null)
                          const SizedBox(width: 8),
                        if (onReject != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: onReject,
                              icon:
                                  const Icon(Icons.cancel_outlined, size: 16),
                              label: const Text('Reject'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.danger,
                                side:
                                    const BorderSide(color: AppColors.danger),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  Color get _color {
    switch (status) {
      case 'approved':
        return const Color(0xFF4CAF50);
      case 'rejected':
        return AppColors.danger;
      default:
        return AppColors.summitGold;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _color),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
            color: _color, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _RejectSheet extends StatefulWidget {
  const _RejectSheet(
      {required this.listingName, required this.controller});

  final String listingName;
  final TextEditingController controller;

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('REJECTION REASON', style: AppTheme.label),
            const SizedBox(height: 4),
            Text('Rejecting: ${widget.listingName}',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 14),
            TextField(
              controller: widget.controller,
              maxLines: 4,
              autofocus: true,
              style: const TextStyle(color: AppColors.textOnDark),
              decoration: InputDecoration(
                hintText:
                    'Explain what the provider needs to fix before resubmitting…',
                hintStyle: const TextStyle(
                    color: AppColors.textFaint, fontSize: 13),
                filled: true,
                fillColor: AppColors.glassFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.glassBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.glassBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: AppColors.summitGold),
                ),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Reject listing',
              icon: Icons.cancel_outlined,
              onPressed: () =>
                  Navigator.of(context).pop(widget.controller.text.trim()),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(null),
                child: const Text('Cancel',
                    style: TextStyle(color: AppColors.textMuted)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Tab 2 — Route closures
// ─────────────────────────────────────────────

class _ClosuresTab extends StatefulWidget {
  const _ClosuresTab();

  @override
  State<_ClosuresTab> createState() => _ClosuresTabState();
}

class _ClosuresTabState extends State<_ClosuresTab> {
  void _addClosure() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.midnight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _AddClosureSheet(
        onAdded: () => setState(() {}),
      ),
    );
  }

  Future<void> _delete(RouteClosure c) async {
    try {
      await MockStore.removeClosure(c.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red.shade900,
          duration: const Duration(seconds: 8),
          content: Text('Supabase error: $e'),
        ));
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final active =
        MockStore.closures.where((c) => c.isActive).toList();
    final upcoming =
        MockStore.closures.where((c) => c.isUpcoming).toList();
    final past = MockStore.closures
        .where((c) => !c.isActive && !c.isUpcoming)
        .toList();

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
          children: [
            if (active.isNotEmpty) ...[
              _SectionHeader(
                  'Active closures', active.length,
                  color: AppColors.danger),
              const SizedBox(height: 8),
              for (final c in active) ...[
                _ClosureCard(
                    closure: c, onDelete: () => _delete(c)),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
            ],
            if (upcoming.isNotEmpty) ...[
              _SectionHeader(
                  'Upcoming', upcoming.length,
                  color: AppColors.summitGold),
              const SizedBox(height: 8),
              for (final c in upcoming) ...[
                _ClosureCard(
                    closure: c, onDelete: () => _delete(c)),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
            ],
            if (past.isNotEmpty) ...[
              _SectionHeader('Past', past.length,
                  color: AppColors.textMuted),
              const SizedBox(height: 8),
              for (final c in past) ...[
                _ClosureCard(
                    closure: c, onDelete: () => _delete(c)),
                const SizedBox(height: 8),
              ],
            ],
            if (MockStore.closures.isEmpty)
              const GlassCard(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No route closures on record.',
                      style: AppTheme.body,
                      textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
        Positioned(
          bottom: 16,
          right: 16,
          child: FloatingActionButton.extended(
            onPressed: _addClosure,
            backgroundColor: AppColors.summitGold,
            foregroundColor: AppColors.deepNight,
            icon: const Icon(Icons.add_road_rounded),
            label: const Text('Add closure',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, this.count, {required this.color});

  final String title;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(title.toUpperCase(),
            style: AppTheme.label.copyWith(color: color)),
        const SizedBox(width: 6),
        Text('$count', style: TextStyle(color: color, fontSize: 12)),
      ],
    );
  }
}

class _ClosureCard extends StatelessWidget {
  const _ClosureCard({required this.closure, required this.onDelete});

  final RouteClosure closure;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isActive = closure.isActive;
    final badgeColor =
        isActive ? AppColors.danger : AppColors.summitGold;

    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.warning_amber_rounded,
                color: badgeColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(closure.route,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14)),
                    ),
                    _StatusBadge(
                        status: isActive ? 'active' : 'upcoming'),
                  ],
                ),
                Text(closure.destination,
                    style: AppTheme.body),
                const SizedBox(height: 4),
                Text(closure.reason,
                    style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                        height: 1.4)),
                const SizedBox(height: 6),
                Text(
                  '${formatDate(closure.start)} – ${formatDate(closure.end)}',
                  style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textFaint,
                      fontWeight: FontWeight.w500),
                ),
                if (closure.mapUrl != null && closure.mapUrl!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final uri = Uri.parse(closure.mapUrl!.trim());
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                    icon: const Icon(Icons.map_outlined, size: 14),
                    label: const Text('Open in Maps', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.summitGold,
                      side: const BorderSide(color: AppColors.summitGold),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded,
                size: 20, color: AppColors.danger),
            tooltip: 'Remove closure',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

class _AddClosureSheet extends StatefulWidget {
  const _AddClosureSheet({required this.onAdded});

  final VoidCallback onAdded;

  @override
  State<_AddClosureSheet> createState() => _AddClosureSheetState();
}

class _AddClosureSheetState extends State<_AddClosureSheet> {
  static const _destinations = [
    'Hunza', 'Skardu', 'Naran-Kaghan', 'Swat',
    'Fairy Meadows', 'Chitral', 'Kumrat', 'Gilgit',
    'Attabad Lake', 'Ghizer', 'Astore',
  ];

  final _routeController = TextEditingController();
  final _reasonController = TextEditingController();
  final _mapUrlController = TextEditingController();
  String _destination = 'Hunza';
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now().add(const Duration(days: 7));
  bool _saving = false;

  Future<void> _pickDate(bool isStart) async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2028),
      initialDate: isStart ? _start : _end,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.summitGold,
            onPrimary: AppColors.deepNight,
            surface: AppColors.midnight,
            onSurface: AppColors.textOnDark,
          ),
        ),
        child: child!,
      ),
    );
    if (date != null && mounted) {
      setState(() {
        if (isStart) {
          _start = date;
          if (!_end.isAfter(_start)) {
            _end = _start.add(const Duration(days: 7));
          }
        } else {
          _end = date;
        }
      });
    }
  }

  Future<void> _submit() async {
    final route = _routeController.text.trim();
    final reason = _reasonController.text.trim();
    if (route.isEmpty || reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in route name and reason.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);

    final mapUrl = _mapUrlController.text.trim();
    final closure = RouteClosure(
      id: 'cls_${DateTime.now().millisecondsSinceEpoch}',
      route: route,
      destination: _destination,
      reason: reason,
      start: _start,
      end: _end,
      mapUrl: mapUrl.isEmpty ? null : mapUrl,
    );
    try {
      await MockStore.addClosure(closure);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: Colors.red.shade900,
          duration: const Duration(seconds: 8),
          content: Text('Supabase error: $e'),
        ));
      }
      widget.onAdded();
      return;
    }
    widget.onAdded();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _routeController.dispose();
    _reasonController.dispose();
    _mapUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ADD ROUTE CLOSURE', style: AppTheme.label),
            const SizedBox(height: 4),
            const Text('Mark a route or destination closed',
                style: AppTheme.title),
            const SizedBox(height: 16),

            // Destination dropdown
            const Text('DESTINATION', style: AppTheme.label),
            const SizedBox(height: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.glassFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: DropdownButton<String>(
                value: _destination,
                isExpanded: true,
                dropdownColor: AppColors.midnight,
                underline: const SizedBox(),
                items: _destinations
                    .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                    .toList(),
                onChanged: (v) => setState(() => _destination = v!),
              ),
            ),
            const SizedBox(height: 12),

            // Route name
            TextField(
              controller: _routeController,
              style: const TextStyle(color: AppColors.textOnDark),
              decoration: _inputDec('Route / road name',
                  hint: 'e.g. KKH — Gilgit to Hunza'),
            ),
            const SizedBox(height: 12),

            // Reason
            TextField(
              controller: _reasonController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textOnDark),
              decoration: _inputDec('Reason',
                  hint:
                      'e.g. Landslide blocking road; clearance est. 7 days'),
            ),
            const SizedBox(height: 12),

            // Google Maps link
            TextField(
              controller: _mapUrlController,
              style: const TextStyle(color: AppColors.textOnDark),
              keyboardType: TextInputType.url,
              decoration: _inputDec('Google Maps link (optional)',
                  hint: 'Paste a Google Maps link to show on the closure'),
            ),
            const SizedBox(height: 12),

            // Date range
            Row(
              children: [
                Expanded(
                  child: _DateTile(
                    label: 'From',
                    date: _start,
                    onTap: () => _pickDate(true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DateTile(
                    label: 'To',
                    date: _end,
                    onTap: () => _pickDate(false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Save closure',
              icon: Icons.add_road_rounded,
              loading: _saving,
              onPressed: _saving ? null : _submit,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDec(String label, {required String hint}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.textFaint),
      hintText: hint,
      hintStyle:
          const TextStyle(color: AppColors.textFaint, fontSize: 12.5),
      filled: true,
      fillColor: AppColors.glassFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.summitGold),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile(
      {required this.label,
      required this.date,
      required this.onTap});

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textFaint,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(formatDate(date),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Tab 3 — Reports
// ─────────────────────────────────────────────

class _ReportsTab extends StatelessWidget {
  const _ReportsTab();

  /// Counts per key, highest first.
  static List<MapEntry<String, int>> _countBy(Iterable<String> keys) {
    final map = <String, int>{};
    for (final k in keys) {
      map[k] = (map[k] ?? 0) + 1;
    }
    return map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  static Widget _emptyNote(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(text, style: AppTheme.body),
      );

  static List<Widget> _bars(List<MapEntry<String, int>> rows, Color color) {
    final max = rows.isEmpty ? 1 : rows.first.value.clamp(1, 1 << 30);
    return [
      for (var i = 0; i < rows.length; i++) ...[
        _BarRow(
            label: rows[i].key, value: rows[i].value, max: max, color: color),
        if (i != rows.length - 1) const SizedBox(height: 10),
      ],
    ];
  }

  Map<String, int> _listingsByStatus() {
    return {
      'Pending':
          MockStore.listings.where((l) => l.status == 'pending').length,
      'Approved':
          MockStore.listings.where((l) => l.status == 'approved').length,
      'Rejected':
          MockStore.listings.where((l) => l.status == 'rejected').length,
    };
  }

  @override
  Widget build(BuildContext context) {
    final byDest = _countBy(MockStore.listings
        .where((l) => l.status == 'approved')
        .map((l) => l.destination));
    final closuresByDest =
        _countBy(MockStore.closures.map((c) => c.destination));
    final byStatus = _listingsByStatus();
    final totalListings = MockStore.listings.length;
    final totalApproved =
        MockStore.listings.where((l) => l.status == 'approved').length;
    final activeClosures =
        MockStore.closures.where((c) => c.isActive).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('PLATFORM OVERVIEW', style: AppTheme.label),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Total\nListings',
                value: '$totalListings',
                icon: Icons.business_outlined,
                color: AppColors.summitGold,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Approved',
                value: '$totalApproved',
                icon: Icons.check_circle_outline,
                color: const Color(0xFF4CAF50),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Active\nClosures',
                value: '$activeClosures',
                icon: Icons.warning_amber_rounded,
                color: AppColors.danger,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        const Text('LISTINGS BY DESTINATION', style: AppTheme.label),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: byDest.isEmpty
                ? [_emptyNote('No approved listings yet.')]
                : _bars(byDest, AppColors.summitGold),
          ),
        ),
        const SizedBox(height: 20),

        const Text('LISTING STATUS BREAKDOWN', style: AppTheme.label),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: byStatus.entries.map((e) {
              Color c;
              switch (e.key) {
                case 'Approved':
                  c = const Color(0xFF4CAF50);
                  break;
                case 'Rejected':
                  c = AppColors.danger;
                  break;
                default:
                  c = AppColors.summitGold;
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _BarRow(
                  label: e.key,
                  value: e.value,
                  max: totalListings.clamp(1, 999),
                  color: c,
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 20),

        const Text('ROUTE CLOSURES BY DESTINATION', style: AppTheme.label),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: closuresByDest.isEmpty
                ? [_emptyNote('No route closures right now.')]
                : _bars(closuresByDest, AppColors.danger),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.value,
    required this.max,
    required this.color,
  });

  final String label;
  final int value;
  final int max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(label,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w500)),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: max > 0 ? value / max : 0,
              minHeight: 8,
              backgroundColor: AppColors.glassFillStrong,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 24,
          child: Text('$value',
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13),
              textAlign: TextAlign.right),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Tab 4 — Account
// ─────────────────────────────────────────────

class _AdminAccountTab extends StatelessWidget {
  const _AdminAccountTab({required this.onTabSelected});

  final void Function(int) onTabSelected;

  Future<void> _signOut(BuildContext context) async {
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
        MaterialPageRoute<void>(
            builder: (_) => const AuthLandingScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassCard(
          strong: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.summitGold,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.admin_panel_settings_rounded,
                    color: AppColors.deepNight, size: 30),
              ),
              const SizedBox(height: 10),
              const Text('Admin',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 18)),
              const Text('Platform administrator',
                  style: AppTheme.body),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              _MenuRow(
                icon: Icons.rate_review_rounded,
                label: 'Pending reviews',
                trailing: Text(
                  '${MockStore.listings.where((l) => l.status == 'pending').length}',
                  style: const TextStyle(
                      color: AppColors.summitGold,
                      fontWeight: FontWeight.w700),
                ),
                onTap: () => onTabSelected(0),
              ),
              const Divider(
                  color: AppColors.glassBorder, indent: 54, height: 1),
              _MenuRow(
                icon: Icons.warning_amber_rounded,
                label: 'Active closures',
                trailing: Text(
                  '${MockStore.closures.where((c) => c.isActive).length}',
                  style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700),
                ),
                onTap: () => onTabSelected(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _MenuRow(
            icon: Icons.logout_rounded,
            label: 'Sign out',
            onTap: () => _signOut(context),
          ),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.summitGold),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14)),
            ),
            if (trailing != null) trailing!,
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppColors.textFaint),
          ],
        ),
      ),
    );
  }
}
