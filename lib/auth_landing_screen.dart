import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'glass_card.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'login_screen.dart';
import 'role_select_screen.dart';

/// Cover page. Deliberately minimal: one primary action (Log in), one
/// secondary path (Create an account), and a quiet link for admins.
class AuthLandingScreen extends StatelessWidget {
  const AuthLandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(flex: 3),
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _BrandMark(),
                      const SizedBox(height: 26),
                      const Text('Travel Planner', style: AppTheme.display),
                      const SizedBox(height: 14),
                      const Text(
                        'Pick your destinations, set a budget, and get one complete '
                        'itinerary — stays, food and transport, costed to the '
                        'last rupee.',
                        style: AppTheme.body,
                      ),
                    ],
                  ),
                ),
                const Spacer(flex: 4),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      PrimaryButton(
                        label: 'Log in',
                        icon: Icons.arrow_forward_rounded,
                        onPressed: () => Navigator.of(context).push(
                          SmoothPageRoute<void>(
                            builder: (_) => const LoginScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _OrDivider(),
                      const SizedBox(height: 16),
                      SecondaryButton(
                        label: 'Create an account',
                        icon: Icons.person_add_alt_outlined,
                        onPressed: () => Navigator.of(context).push(
                          SmoothPageRoute<void>(
                            builder: (_) => const RoleSelectScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Center(child: AdminEntryLink()),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      width: 66,
      decoration: BoxDecoration(
        color: AppColors.glassFillStrong,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.glassBorderBright, width: 1.2),
      ),
      child: const Icon(
        Icons.terrain_rounded,
        size: 34,
        color: AppColors.summitGold,
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppColors.glassBorder, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('NEW HERE', style: AppTheme.label),
        ),
        const Expanded(child: Divider(color: AppColors.glassBorder, height: 1)),
      ],
    );
  }
}

/// Admins do not self-register. This is the quiet separate door for them.
class AdminEntryLink extends StatelessWidget {
  const AdminEntryLink({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => _showAdminSheet(context),
      icon: const Icon(
        Icons.shield_outlined,
        size: 17,
        color: AppColors.textFaint,
      ),
      label: const Text(
        'Administrator access',
        style: TextStyle(
          color: AppColors.textFaint,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }

  void _showAdminSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: GlassCard(
          strong: true,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  height: 4,
                  width: 44,
                  decoration: BoxDecoration(
                    color: AppColors.glassBorderBright,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Icon(
                Icons.shield_outlined,
                color: AppColors.summitGold,
                size: 30,
              ),
              const SizedBox(height: 14),
              const Text('Administrator access', style: AppTheme.title),
              const SizedBox(height: 10),
              const Text(
                'Admin accounts are not open for registration. They are '
                'created internally and used to verify provider listings, '
                'close routes and read reports.',
                style: AppTheme.body,
              ),
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'Continue to admin login',
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).push(
                    SmoothPageRoute<void>(
                      builder: (_) => const LoginScreen(isAdmin: true),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
