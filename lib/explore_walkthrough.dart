import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'tutorial_sheet.dart' show isScreenAlive;

/// Shows the walkthrough on first launch. Pass [force] = true to replay.
Future<void> showExploreWalkthroughIfNeeded(
  BuildContext context, {
  required GlobalKey filterBtnKey,
  required GlobalKey searchFieldKey,
  required GlobalKey tabBarKey,
  required GlobalKey destChipsKey,
  required GlobalKey closuresBannerKey,
  required GlobalKey navExploreKey,
  required GlobalKey navTripsKey,
  required GlobalKey navAccountKey,
  GlobalKey? navSupportKey,
  bool force = false,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (!force && (prefs.getBool('explore_walkthrough_shown') ?? false)) return;
  if (!context.mounted) return;

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (_, __, ___) => _WalkthroughOverlay(
      steps: [
        // 1. Filter
        _CoachStep(
          targetKey: filterBtnKey,
          icon: Icons.tune_rounded,
          title: 'Refine Your Results',
          description:
              'Open the filter panel to narrow results by travel dates, group size, budget, or category.',
          padding: 10,
        ),
        // 2. Live Route Closures
        _CoachStep(
          targetKey: closuresBannerKey,
          icon: Icons.warning_amber_rounded,
          title: 'Live Route Closures',
          description:
              'This banner alerts you to active road closures or seasonal restrictions. Tap it to see affected routes and plan safe detours before heading out.',
          padding: 10,
        ),
        // 3a. Search bar
        _CoachStep(
          targetKey: searchFieldKey,
          icon: Icons.search_rounded,
          title: 'Search Destinations & Listings',
          description:
              'Type a destination, hotel name, transport service, or restaurant. Results update instantly across all categories.',
          padding: 10,
        ),
        // 3b. Destination chips
        _CoachStep(
          targetKey: destChipsKey,
          icon: Icons.place_rounded,
          title: 'Browse Destinations',
          description:
              'Tap destination chips — Gilgit, Hunza, Skardu and more — to filter listings. Select up to 3, then tap "Get Itinerary" for a full suggested plan.',
          padding: 8,
        ),
        // 3c. Category tab bar (Stays → Transport → Food)
        _CoachStep(
          targetKey: tabBarKey,
          icon: Icons.category_rounded,
          title: 'Explore by Category',
          description:
              'Switch between Stays (hotels & guesthouses), Transport (jeeps & coaches), and Food (restaurants & cafes) to browse each listing type.',
          padding: 8,
        ),
        // 4a. Bottom nav — Explore
        _CoachStep(
          targetKey: navExploreKey,
          icon: Icons.explore_rounded,
          title: 'Explore Tab',
          description:
              'Your main discovery hub — browse destinations, search listings, and build itineraries all from here.',
          padding: 14,
        ),
        // 4b. Bottom nav — My Trips
        _CoachStep(
          targetKey: navTripsKey,
          icon: Icons.map_rounded,
          title: 'My Trips',
          description:
              'View and manage your saved itineraries. Trips are stored offline so you can access them without internet on the go.',
          padding: 14,
        ),
        // 4c. Bottom nav — My Account
        _CoachStep(
          targetKey: navAccountKey,
          icon: Icons.person_rounded,
          title: 'My Account',
          description:
              'Manage your profile, provider dashboard, trip history, and account settings. You can also replay this tour from here anytime.',
          padding: 14,
        ),
        // 4d. Bottom nav — Customer Support
        if (navSupportKey != null)
          _CoachStep(
            targetKey: navSupportKey,
            icon: Icons.headset_mic_rounded,
            title: 'Customer Support',
            description:
                'Need help with a trip, booking or listing? Send our team a message here and we will reply by email.',
            padding: 14,
          ),
      ],
    ),
  );

  // Not seen if this screen was thrown away while the overlay was up.
  if (!context.mounted || !isScreenAlive(context)) return;
  await prefs.setBool('explore_walkthrough_shown', true);
}

class _CoachStep {
  const _CoachStep({
    required this.targetKey,
    required this.title,
    required this.description,
    required this.icon,
    this.padding = 8,
  });
  final GlobalKey targetKey;
  final String title;
  final String description;
  final IconData icon;
  final double padding;
}

class _WalkthroughOverlay extends StatefulWidget {
  const _WalkthroughOverlay({required this.steps});
  final List<_CoachStep> steps;

  @override
  State<_WalkthroughOverlay> createState() => _WalkthroughOverlayState();
}

class _WalkthroughOverlayState extends State<_WalkthroughOverlay>
    with SingleTickerProviderStateMixin {
  int _step = 0;
  late final AnimationController _anim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));
    _fadeAnim = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_step < widget.steps.length - 1) {
      await _anim.reverse();
      // Skip steps whose target widget isn't rendered (e.g. closures banner
      // when there are no active closures).
      var next = _step + 1;
      while (next < widget.steps.length - 1 &&
          _getRect(widget.steps[next]) == null) {
        next++;
      }
      setState(() => _step = next);
      _anim.forward();
    } else {
      Navigator.of(context).pop();
    }
  }

  Rect? _getRect(_CoachStep step) {
    final ctx = step.targetKey.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final size = box.size;
    final pos = box.localToGlobal(Offset.zero);
    return Rect.fromLTWH(pos.dx, pos.dy, size.width, size.height)
        .inflate(step.padding);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_step];
    final spotRect = _getRect(step);
    final screenSize = MediaQuery.of(context).size;
    final isLast = _step == widget.steps.length - 1;
    final topPad = MediaQuery.of(context).padding.top;

    return FadeTransition(
      opacity: _fadeAnim,
      child: GestureDetector(
        onTap: _next,
        child: Stack(
          children: [
            // Dark overlay with spotlight hole
            if (spotRect != null)
              CustomPaint(
                size: screenSize,
                painter: _SpotlightPainter(rect: spotRect),
              )
            else
              Container(color: Colors.black.withAlpha(170)),

            // Tooltip card — placed strictly below when target is in top half,
            // strictly above when target is in bottom half.
            _TooltipCard(
              step: step,
              spotRect: spotRect,
              screenSize: screenSize,
              isLast: isLast,
              onNext: _next,
            ),

            // Skip button — top-left so it never overlaps the filter button
            // which lives at the top-right of the app bar.
            Positioned(
              top: topPad + 12,
              left: 16,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.glassFillStrong,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: const Text(
                    'Skip tour',
                    style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({required this.rect});
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16));

    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(fullRect)
      ..addRRect(rrect);

    canvas.drawPath(path, Paint()..color = Colors.black.withAlpha(175));

    // Gold glow border around spotlight
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = AppColors.summitGold.withAlpha(200)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.rect != rect;
}

class _TooltipCard extends StatelessWidget {
  const _TooltipCard({
    required this.step,
    required this.spotRect,
    required this.screenSize,
    required this.isLast,
    required this.onNext,
  });
  final _CoachStep step;
  final Rect? spotRect;
  final Size screenSize;
  final bool isLast;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    const cardWidth = 290.0;
    // Use a generous estimate so the "above" calculation never undershoots.
    const cardEstimatedHeight = 220.0;
    const margin = 16.0;
    // Gap between the spotlight ring and the card edge.
    const gap = 20.0;
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    double top;
    if (spotRect != null) {
      final screenMid = screenSize.height / 2;
      if (spotRect!.center.dy < screenMid) {
        // Target is in the TOP half — place card BELOW the spotlight.
        top = spotRect!.bottom + gap;
        // Clamp so card doesn't overflow the bottom of the screen.
        final maxTop =
            screenSize.height - bottomPad - cardEstimatedHeight - margin;
        top = top.clamp(0.0, maxTop);
      } else {
        // Target is in the BOTTOM half — place card ABOVE the spotlight.
        top = spotRect!.top - cardEstimatedHeight - gap;
        // Clamp so card doesn't go behind the status bar.
        top = top.clamp(topPad + margin, screenSize.height.toDouble());
      }
    } else {
      top = screenSize.height / 2 - cardEstimatedHeight / 2;
    }

    double left = spotRect != null
        ? spotRect!.center.dx - cardWidth / 2
        : screenSize.width / 2 - cardWidth / 2;
    left = left.clamp(margin, screenSize.width - cardWidth - margin);

    return Positioned(
      left: left,
      top: top,
      width: cardWidth,
      child: GestureDetector(
        onTap: () {},
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.midnight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorderBright, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(100),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon + title row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.summitGold.withAlpha(30),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(step.icon,
                        size: 18, color: AppColors.summitGold),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      step.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppColors.textOnDark,
                          decoration: TextDecoration.none),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                step.description,
                style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                    height: 1.55,
                    decoration: TextDecoration.none),
              ),
              const SizedBox(height: 14),
              // Next / Done button
              GestureDetector(
                onTap: onNext,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.summitGold,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isLast ? 'Done!' : 'Next',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppColors.deepNight,
                            decoration: TextDecoration.none),
                      ),
                      if (!isLast) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.arrow_forward_rounded,
                            size: 14, color: AppColors.deepNight),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
