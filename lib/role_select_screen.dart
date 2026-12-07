import 'package:flutter/material.dart';

import 'user_role.dart';
import 'app_theme.dart';
import 'auth_header.dart';
import 'glass_card.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'auth_landing_screen.dart' show AdminEntryLink;
import 'signup_screen.dart';

/// Step 1 of sign-up: who are you?
///
/// Only Traveler and Service Provider appear here. Admin is reached through
/// the separate link at the bottom.
class RoleSelectScreen extends StatefulWidget {
  const RoleSelectScreen({super.key});

  @override
  State<RoleSelectScreen> createState() => _RoleSelectScreenState();
}

class _RoleSelectScreenState extends State<RoleSelectScreen> {
  UserRole? _selected;

  void _continue() {
    final role = _selected;
    if (role == null) return;

    Navigator.of(context).push(
      SmoothPageRoute<void>(builder: (_) => SignupScreen(role: role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GlassCard(
                  strong: true,
                  padding: EdgeInsets.all(20),
                  child: AuthHeader(
                    eyebrow: 'Step 1 of 2',
                    title: 'Create account',
                    subtitle:
                        'How will you use Travel Planner? You can only pick '
                        'one — it decides what the app shows you.',
                  ),
                ),
                const SizedBox(height: 28),
                for (final role in UserRole.values) ...[
                  _RoleOption(
                    role: role,
                    selected: _selected == role,
                    onTap: () => setState(() => _selected = role),
                  ),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 10),
                PrimaryButton(
                  label: _selected == null
                      ? 'Select an option'
                      : 'Continue as ${_selected!.label}',
                  icon: _selected == null ? null : Icons.arrow_forward_rounded,
                  onPressed: _selected == null ? null : _continue,
                ),
                const SizedBox(height: 16),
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

class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final UserRole role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      strong: selected,
      padding: const EdgeInsets.all(18),
      borderColor: selected ? AppColors.summitGold : AppColors.glassBorder,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 46,
            width: 46,
            decoration: BoxDecoration(
              color:
                  selected ? AppColors.summitGold : AppColors.glassFillStrong,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? AppColors.summitGold
                    : AppColors.glassBorderBright,
              ),
            ),
            child: Icon(
              role.icon,
              size: 23,
              color: selected ? AppColors.deepNight : AppColors.textOnDark,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        role.label,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textOnDark,
                        ),
                      ),
                    ),
                    _RadioDot(selected: selected),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  role.tagline,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.summitGold,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  role.description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 22,
      width: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.summitGold : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.summitGold : AppColors.glassBorderBright,
          width: 1.6,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded,
              size: 15, color: AppColors.deepNight)
          : null,
    );
  }
}
