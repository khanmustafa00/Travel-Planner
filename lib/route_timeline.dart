import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'transport_route.dart';

/// Vertical timeline of every place on a route, in the order the traveler
/// reaches them: start, each stop, end. A reversed leg is drawn End → Start.
class RouteTimeline extends StatelessWidget {
  const RouteTimeline({super.key, required this.leg});

  final RouteLeg leg;

  @override
  Widget build(BuildContext context) {
    final places = leg.sequence;
    return Column(
      key: const ValueKey('route_timeline'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < places.length; i++)
          _TimelineRow(
            place: places[i],
            caption: i == 0
                ? 'Start'
                : i == places.length - 1
                    ? 'End'
                    : 'Stop $i',
            isEnd: i == 0 || i == places.length - 1,
            first: i == 0,
            last: i == places.length - 1,
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.place,
    required this.caption,
    required this.isEnd,
    required this.first,
    required this.last,
  });

  final String place;
  final String caption;
  final bool isEnd;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: first ? Colors.transparent : AppColors.glassBorder,
                  ),
                ),
                Container(
                  width: isEnd ? 14 : 10,
                  height: isEnd ? 14 : 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isEnd ? AppColors.summitGold : AppColors.midnight,
                    border: Border.all(color: AppColors.summitGold, width: 2),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : AppColors.glassBorder,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(place,
                      style: TextStyle(
                          fontSize: isEnd ? 14.5 : 13.5,
                          fontWeight: isEnd ? FontWeight.w700 : FontWeight.w500,
                          color: AppColors.textOnDark)),
                  Text(caption.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 10,
                          letterSpacing: 0.8,
                          color: AppColors.textFaint)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet with a route's full stop sequence.
Future<void> showRouteDetailsSheet(
  BuildContext context, {
  required String title,
  required RouteLeg leg,
  String? subtitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.midnight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: AppTheme.title),
              const SizedBox(height: 4),
              Text(
                subtitle ??
                    (leg.hasStops
                        ? '${leg.stops.length} stop${leg.stops.length == 1 ? '' : 's'} on the way'
                        : 'Direct route, no stops'),
                style: AppTheme.body,
              ),
              const SizedBox(height: 14),
              const Text('YOUR ROUTE', style: AppTheme.label),
              const SizedBox(height: 6),
              RouteTimeline(leg: leg),
            ],
          ),
        ),
      ),
    ),
  );
}
