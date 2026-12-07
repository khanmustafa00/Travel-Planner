import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_session.dart';
import 'admin_dashboard_screen.dart';
import 'app_session.dart';
import 'google_auth_service.dart';
import 'auth_landing_screen.dart';
import 'app_theme.dart';
import 'mock_data.dart';
import 'reset_password_screen.dart';
import 'traveler_home_screen.dart';

final _navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://fgjvijitdsmvxzkmmhaj.supabase.co',
    publishableKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZnanZpaml0ZHNtdnh6a21taGFqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY0MDA5NDIsImV4cCI6MjExMTk3Njk0Mn0.Iv_RnLfpczmxF3mySc_ExgzZaxsOotVk9iwgIbn9-HU',
  );
  runApp(const TravelPlannerApp());
}

class TravelPlannerApp extends StatefulWidget {
  const TravelPlannerApp({super.key});

  @override
  State<TravelPlannerApp> createState() => _TravelPlannerAppState();
}

class _TravelPlannerAppState extends State<TravelPlannerApp> {
  late final StreamSubscription<AuthState> _authSub;

  @override
  void initState() {
    super.initState();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        _navigatorKey.currentState?.pushAndRemoveUntil(
          SmoothPageRoute<void>(builder: (_) => const ResetPasswordScreen()),
          (route) => false,
        );
      } else if (data.event == AuthChangeEvent.signedIn) {
        // Login / sign-up screens navigate on their own. Reacting here too
        // pushed a second home screen (two walkthroughs, Quick Tips lost).
        if (AppSession.shouldHandleDeepLinkSignIn()) {
          _handleDeepLinkSignIn(data.session);
        }
      } else if (data.event == AuthChangeEvent.signedOut) {
        AppSession.reset();
        GoogleAuthService.signOutQuietly();
      }
    });
  }

  /// Handles sessions that arrive from outside the app's own screens —
  /// email-confirmation deep links and the web Google OAuth redirect: if
  /// Supabase has a session but SharedPreferences doesn't know about it yet,
  /// resolve the account (role read from the existing profile, never
  /// overwritten) and navigate to the right home screen.
  Future<void> _handleDeepLinkSignIn(dynamic session) async {
    if (session == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('session_logged_in') ?? false) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final decision = await AccountSession.establish(user);
    final isAdmin = decision.isAdmin;
    final name = decision.name;
    if (!AppSession.shouldHandleDeepLinkSignIn()) return;
    AppSession.inAppSignIn = true; // handled; ignore further signedIn events
    if (isAdmin) {
      _navigatorKey.currentState?.pushAndRemoveUntil(
        SmoothPageRoute<void>(builder: (_) => const AdminDashboardScreen()),
        (route) => false,
      );
    } else {
      _navigatorKey.currentState?.pushAndRemoveUntil(
        SmoothPageRoute<void>(builder: (_) => TravelerHomeScreen(name: name)),
        (route) => false,
      );
    }
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Travel Planner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const _StartupRouter(),
    );
  }
}

class _StartupRouter extends StatefulWidget {
  const _StartupRouter();

  @override
  State<_StartupRouter> createState() => _StartupRouterState();
}

class _StartupRouterState extends State<_StartupRouter> {
  @override
  void initState() {
    super.initState();
    // A session that already exists at startup (restored, or the web Google
    // OAuth redirect) is routed here; main.dart's replayed signedIn event
    // must not push a second home screen for it.
    if (Supabase.instance.client.auth.currentUser != null) {
      AppSession.startupHandledSession = true;
    }
    _route();
  }

  Future<void> _route() async {
    final errors = <String>[];
    final e1 = await MockStore.loadSavedItineraries();
    if (e1 != null) errors.add('Trips: $e1');
    final e2 = await MockStore.loadListings();
    if (e2 != null) errors.add('Listings: $e2');
    final e3 = await MockStore.loadClosures();
    if (e3 != null) errors.add('Closures: $e3');
    final e4 = await MockStore.loadDestinationRequests();
    if (e4 != null) errors.add('Destination requests: $e4');
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    // Restore the real Supabase user ID into MockStore so provider-owned
    // listings are associated with the correct account.
    final supabaseUser = Supabase.instance.client.auth.currentUser;
    if (supabaseUser != null) {
      MockStore.currentProviderId = supabaseUser.id;
      // If Supabase has a valid session but SP flag is missing (e.g. the user
      // just confirmed their email via deep link, or came back from the web
      // Google redirect), resolve the account — role read from the existing
      // profile/metadata, a brand-new Google user's profile filled in — and
      // hydrate SP so the routing logic below goes to the right home screen.
      if (!(prefs.getBool('session_logged_in') ?? false)) {
        await AccountSession.establish(supabaseUser);
        await MockStore.loadSavedItineraries();
      }
    }

    if (!mounted) return;
    final loggedIn = prefs.getBool('session_logged_in') ?? false;
    if (loggedIn) {
      final isAdmin = prefs.getBool('session_is_admin') ?? false;
      final name = prefs.getString('session_name') ?? 'Traveler';
      if (isAdmin) {
        MockStore.isAdminSession = true;
        Navigator.of(context).pushReplacement(
          SmoothPageRoute<void>(builder: (_) => const AdminDashboardScreen()),
        );
      } else {
        Navigator.of(context).pushReplacement(
          SmoothPageRoute<void>(builder: (_) => TravelerHomeScreen(name: name)),
        );
      }
    } else {
      Navigator.of(context).pushReplacement(
        SmoothPageRoute<void>(builder: (_) => const AuthLandingScreen()),
      );
    }
    // Show Supabase load errors after navigation so the destination screen's
    // ScaffoldMessenger is active.
    if (errors.isNotEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(_navigatorKey.currentContext!).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade900,
            duration: const Duration(seconds: 8),
            content: Text(
              'Supabase sync failed — running from local cache.\n'
              '${errors.first}',
            ),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Center(
        child: SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.summitGold,
          ),
        ),
      ),
    );
  }
}
