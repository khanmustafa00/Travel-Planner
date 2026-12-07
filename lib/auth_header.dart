import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Back chevron + eyebrow label + title + subtitle. Keeps every auth screen
/// below the cover page visually identical.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Material(
            color: AppColors.glassFill,
            shape: const CircleBorder(
              side: BorderSide(color: AppColors.glassBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
              color: AppColors.textOnDark,
              tooltip: 'Back',
            ),
          ),
        ),
        const SizedBox(height: 26),
        Text(eyebrow.toUpperCase(), style: AppTheme.label),
        const SizedBox(height: 10),
        Text(title, style: AppTheme.display),
        const SizedBox(height: 12),
        Text(subtitle, style: AppTheme.body),
      ],
    );
  }
}
