import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Frosted-glass panel that the auth forms sit on. The blur is what makes a
/// photographic background look deliberate rather than noisy.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.radius = 26,
    this.blurSigma = 12,
    this.strong = false,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blurSigma;

  /// A slightly more opaque fill, for cards that carry a lot of text.
  final bool strong;

  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final BorderRadius shape = BorderRadius.circular(radius);

    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: strong ? AppColors.glassFillStrong : AppColors.glassFill,
            borderRadius: shape,
            border: Border.all(
              color: borderColor ?? AppColors.glassBorder,
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: shape,
              splashColor: AppColors.glassFill,
              highlightColor: Colors.transparent,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
