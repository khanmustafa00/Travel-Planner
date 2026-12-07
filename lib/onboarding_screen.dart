import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'auth_landing_screen.dart';
import 'mountain_backdrop.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _ctrl = PageController();
  int _page = 0;

  static const _steps = [
    _Step(
      icon: Icons.terrain_rounded,
      title: 'Welcome to Travel Planner',
      body:
          'Your all-in-one guide to planning trips across northern Pakistan — Gilgit-Baltistan and KPK.',
    ),
    _Step(
      icon: Icons.explore_outlined,
      title: 'Explore Listings',
      body:
          'Browse approved hotels, transport services and restaurants. Use the search bar or tap a destination chip to filter.',
    ),
    _Step(
      icon: Icons.auto_awesome_rounded,
      title: 'Get a Full Itinerary',
      body:
          'Select up to 3 destinations, set your dates, group size and budget — then tap "Get Itinerary" for a costed plan.',
    ),
    _Step(
      icon: Icons.map_outlined,
      title: 'Save & Access Offline',
      body:
          'Your saved trips appear in My Trips. Remove a trip and it moves to Saved History in your profile.',
    ),
    _Step(
      icon: Icons.storefront_outlined,
      title: 'List Your Business',
      body:
          'Are you a hotel or transport provider? Go to Account → Provider Dashboard to submit your listing for review.',
    ),
  ];

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done', true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      SmoothPageRoute<void>(builder: (_) => const AuthLandingScreen()),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _steps.length - 1;
    return MountainBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            // Skip button
            Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: _finish,
                child: const Text('Skip',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
              ),
            ),

            // Page content
            Expanded(
              child: PageView.builder(
                controller: _ctrl,
                itemCount: _steps.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => _StepView(step: _steps[i]),
              ),
            ),

            // Dot indicators
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_steps.length, (i) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
                  width: i == _page ? 22 : 7,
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

            // Next / Get Started button
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
              child: FilledButton(
                onPressed: isLast
                    ? _finish
                    : () => _ctrl.nextPage(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeInOut,
                        ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.summitGold,
                  foregroundColor: AppColors.deepNight,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                child: Text(isLast ? 'Get Started' : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step {
  const _Step({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;
}

class _StepView extends StatelessWidget {
  const _StepView({required this.step});
  final _Step step;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              color: AppColors.glassFillStrong,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.glassBorderBright, width: 1.5),
            ),
            child: Icon(step.icon, size: 42, color: AppColors.summitGold),
          ),
          const SizedBox(height: 32),
          Text(step.title,
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textOnDark,
                  height: 1.2),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text(step.body,
              style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textMuted,
                  height: 1.6),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
