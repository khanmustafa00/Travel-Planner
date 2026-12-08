import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:travel_planner/app_session.dart';
import 'package:travel_planner/explore_walkthrough.dart';
import 'package:travel_planner/onboarding_controller.dart';

/// A stand-in for the Explore tab: every key the walkthrough spotlights,
/// and a hook that starts onboarding the same way `_ExploreTabState` does.
class _Host extends StatefulWidget {
  const _Host({required this.onReady});
  final void Function(BuildContext context, Future<void> Function(bool) walk)
      onReady;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final keys = List.generate(9, (_) => GlobalKey());

  Future<void> walk(bool force) => showExploreWalkthroughIfNeeded(
        context,
        filterBtnKey: keys[0],
        closuresBannerKey: keys[1],
        searchFieldKey: keys[2],
        destChipsKey: keys[3],
        tabBarKey: keys[4],
        navExploreKey: keys[5],
        navTripsKey: keys[6],
        navAccountKey: keys[7],
        navSupportKey: keys[8],
        force: force,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => widget.onReady(context, walk));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          for (var i = 0; i < 5; i++)
            SizedBox(key: keys[i], height: 60, child: Text('target $i')),
        ],
      ),
      bottomNavigationBar: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 5; i < 9; i++)
            SizedBox(key: keys[i], width: 40, height: 40),
        ],
      ),
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpHost(WidgetTester tester,
    {bool doubleStart = false}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: _Host(onReady: (ctx, walk) {
      OnboardingController.run(ctx, walkthrough: walk);
      // Simulates the old bug: a second Explore tab starting its own tours.
      if (doubleStart) OnboardingController.run(ctx, walkthrough: walk);
    }),
  ));
  await _settle(tester);
}

Future<void> _finishQuickTips(WidgetTester tester) async {
  await tester.tap(find.text('Skip'));
  await _settle(tester);
}

void main() {
  setUp(() {
    OnboardingController.reset();
    AppSession.inAppSignIn = false;
  });

  testWidgets('first launch: Quick Tips first, walkthrough only after it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpHost(tester);

    expect(find.text('Quick Tips'), findsOneWidget);
    expect(find.text('Refine Your Results'), findsNothing);

    await _finishQuickTips(tester);

    expect(find.text('Quick Tips'), findsNothing);
    expect(find.text('Refine Your Results'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tutorial_shown'), isTrue);
    expect(prefs.getBool('explore_walkthrough_shown'), isNull);
  });

  testWidgets('two concurrent starts show ONE tips sheet and ONE walkthrough',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpHost(tester, doubleStart: true);

    expect(find.text('Quick Tips'), findsOneWidget);
    await _finishQuickTips(tester);

    expect(find.text('Quick Tips'), findsNothing);
    expect(find.text('Refine Your Results'), findsOneWidget);
    expect(find.text('Skip tour'), findsOneWidget);
  });

  testWidgets('walkthrough follows Filter → Closures → Search → … order',
      (tester) async {
    SharedPreferences.setMockInitialValues({'tutorial_shown': true});
    await _pumpHost(tester);

    expect(find.text('Quick Tips'), findsNothing);
    const order = [
      'Refine Your Results',
      'Live Route Closures',
      'Search Destinations & Listings',
      'Browse Destinations',
      'Explore by Category',
      'Explore Tab',
      'My Trips',
      'My Account',
      'Customer Support',
    ];
    for (var i = 0; i < order.length; i++) {
      expect(find.text(order[i]), findsOneWidget, reason: 'step $i');
      expect(find.textContaining(RegExp(r'\d+\s*/\s*\d+')), findsNothing,
          reason: 'no step counter');
      if (i < order.length - 1) {
        await tester.tap(find.text('Next'));
        await _settle(tester);
      }
    }
  });

  testWidgets('returning user sees nothing', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'tutorial_shown': true, 'explore_walkthrough_shown': true});
    await _pumpHost(tester);
    expect(find.text('Quick Tips'), findsNothing);
    expect(find.text('Refine Your Results'), findsNothing);
  });

  testWidgets('Skip Tour marks the walkthrough as seen; replay forces it back',
      (tester) async {
    SharedPreferences.setMockInitialValues({'tutorial_shown': true});
    late BuildContext hostCtx;
    late Future<void> Function(bool) hostWalk;
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: _Host(onReady: (ctx, walk) {
        hostCtx = ctx;
        hostWalk = walk;
        OnboardingController.run(ctx, walkthrough: walk);
      }),
    ));
    await _settle(tester);

    // Skip Tour sits at the top-left.
    final skip = find.text('Skip tour');
    expect(skip, findsOneWidget);
    expect(tester.getCenter(skip).dx, lessThan(430 / 2));
    await tester.tap(skip);
    await _settle(tester);
    expect(find.text('Refine Your Results'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('explore_walkthrough_shown'), isTrue);

    // Account → replay: walkthrough again, Quick Tips NOT shown, still seen.
    OnboardingController.run(hostCtx, walkthrough: hostWalk, force: true);
    await _settle(tester);
    expect(find.text('Quick Tips'), findsNothing);
    expect(find.text('Refine Your Results'), findsOneWidget);
    expect(prefs.getBool('tutorial_shown'), isTrue);
  });

  testWidgets('tips are NOT marked seen when their screen is thrown away',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final navKey = GlobalKey<NavigatorState>();
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      home: _Host(onReady: (ctx, walk) =>
          OnboardingController.run(ctx, walkthrough: walk)),
    ));
    await _settle(tester);
    expect(find.text('Quick Tips'), findsOneWidget);

    // What the duplicate deep-link push used to do: replace everything.
    navKey.currentState!.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => _Host(onReady: (ctx, walk) =>
            OnboardingController.run(ctx, walkthrough: walk)),
      ),
      (_) => false,
    );
    await _settle(tester);

    // The new screen takes over and still shows Quick Tips exactly once.
    expect(find.text('Quick Tips'), findsOneWidget);
    await _finishQuickTips(tester);
    expect(find.text('Refine Your Results'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tutorial_shown'), isTrue);
  });

  test('in-app sign-in suppresses the deep-link home push', () {
    AppSession.inAppSignIn = false;
    expect(AppSession.shouldHandleDeepLinkSignIn(), isTrue);
    AppSession.inAppSignIn = true;
    expect(AppSession.shouldHandleDeepLinkSignIn(), isFalse);
  });
}
