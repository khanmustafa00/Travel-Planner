import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// Shows a quick-tips tour after the user's first login.
/// Highlights specific buttons / UI areas with icons and descriptions.
Future<void> showTutorialIfNeeded(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('tutorial_shown') ?? false) return;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: false,
    builder: (_) => const _TutorialSheet(),
  );
  // Only count it as seen if the screen that showed it is still alive. If the
  // route was thrown away mid-sheet the user never really saw the tips.
  if (!context.mounted || !isScreenAlive(context)) return;
  await prefs.setBool('tutorial_shown', true);
}

/// True while [context] is mounted AND its route is still on the navigator.
/// A route removed by `pushAndRemoveUntil` stays mounted while it animates
/// out, so `mounted` alone is not enough.
bool isScreenAlive(BuildContext context) {
  if (!context.mounted) return false;
  return ModalRoute.of(context)?.isActive ?? true;
}

class _TutorialSheet extends StatefulWidget {
  const _TutorialSheet();

  @override
  State<_TutorialSheet> createState() => _TutorialSheetState();
}

class _TutorialSheetState extends State<_TutorialSheet> {
  final _ctrl = PageController();
  int _page = 0;

  static const _tips = [
    _Tip(
      icon: Icons.place_rounded,
      location: 'Explore tab → destination chips',
      locationIcon: Icons.explore_rounded,
      title: 'Pick Your Destinations',
      body:
          'Tap the destination chips (Gilgit, Hunza, Skardu…) just below the search bar. Select up to 3 to filter listings and unlock the itinerary builder.',
    ),
    _Tip(
      icon: Icons.search_rounded,
      location: 'Explore tab → search bar at top',
      locationIcon: Icons.explore_rounded,
      title: 'Search Listings',
      body:
          'Type any hotel name, transport service, or restaurant in the search bar. Results update as you type across all tabs.',
    ),
    _Tip(
      icon: Icons.bookmark_add_outlined,
      location: 'Any listing card → bookmark icon',
      locationIcon: Icons.bookmark_rounded,
      title: 'Build an Itinerary',
      body:
          'Tap the bookmark icon on a listing card to select it, then tap the golden "Build Itinerary" bar. Or pick destinations and tap "Get Itinerary" for a full suggested plan.',
    ),
    _Tip(
      icon: Icons.delete_outline_rounded,
      location: 'My Trips tab → trip card → trash icon',
      locationIcon: Icons.map_rounded,
      title: 'Remove & View History',
      body:
          'In My Trips (bottom bar), tap the trash icon on a saved trip to remove it. It moves to Saved History in Account → Saved History so you can view it later.',
    ),
    _Tip(
      icon: Icons.storefront_outlined,
      location: 'Account tab → Provider Dashboard',
      locationIcon: Icons.person_rounded,
      title: 'Add or Edit Your Listing',
      body:
          'If you run a hotel, transport service or restaurant, go to Account → Provider Dashboard. Tap "Create a listing" to add one, or the edit button on any existing listing to update it.',
    ),
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _tips.length - 1;
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: const BoxDecoration(
        color: AppColors.midnight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 2),
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 4),
            child: Row(
              children: [
                const Icon(Icons.lightbulb_outline_rounded,
                    color: AppColors.summitGold, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Quick Tips',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.textOnDark)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Skip',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                ),
              ],
            ),
          ),

          // Page content
          Expanded(
            child: PageView.builder(
              controller: _ctrl,
              itemCount: _tips.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => _TipView(tip: _tips[i]),
            ),
          ),

          // Dot indicators
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_tips.length, (i) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                width: i == _page ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == _page
                      ? AppColors.summitGold
                      : AppColors.glassBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),

          // Next / Done button
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: FilledButton(
              onPressed: isLast
                  ? () => Navigator.of(context).pop()
                  : () => _ctrl.nextPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.summitGold,
                foregroundColor: AppColors.deepNight,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700),
              ),
              child: Text(isLast ? 'Got it!' : 'Next'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tip {
  const _Tip({
    required this.icon,
    required this.location,
    required this.locationIcon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String location;
  final IconData locationIcon;
  final String title;
  final String body;
}

class _TipView extends StatelessWidget {
  const _TipView({required this.tip});
  final _Tip tip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Large button icon
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.glassFillStrong,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.glassBorderBright, width: 1.5),
            ),
            child: Icon(tip.icon, size: 38, color: AppColors.summitGold),
          ),
          const SizedBox(height: 20),

          // "Where to find it" pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.glassFill,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(tip.locationIcon, size: 13, color: AppColors.summitGold),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    tip.location,
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            tip.title,
            style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textOnDark,
                height: 1.2),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            tip.body,
            style: const TextStyle(
                fontSize: 14,
                color: AppColors.textMuted,
                height: 1.6),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
