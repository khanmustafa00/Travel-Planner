import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Single source of truth for colours. Change these and the whole app follows.
class AppColors {
  AppColors._();

  // Navy and slate tones inspired by the Karakoram at dusk.
  static const Color deepNight = Color(0xFF071827);
  static const Color midnight = Color(0xFF10283D);
  static const Color glacier = Color(0xFF1E3A52);
  static const Color haze = Color(0xFF71869A);

  // Cool silver accents contrast with the deep navy surfaces.
  static const Color summitGold = Color(0xFFC3CCD5);
  static const Color summitGoldDark = Color(0xFF9BAAB8);

  // Text
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color textMuted = Color(0xB3FFFFFF); // white 70%
  static const Color textFaint = Color(0x80FFFFFF); // white 50%

  // Glass surfaces (ARGB hex keeps us clear of deprecated withOpacity).
  static const Color glassFill = Color(0x661A1A2E); // dark navy 40%
  static const Color glassFillStrong = Color(0x991A1A2E); // dark navy 60%
  static const Color glassBorder = Color(0x40FFFFFF); // white 25%
  static const Color glassBorderBright = Color(0x70FFFFFF); // white 44%

  static const Color danger = Color(0xFFE58B91);
}

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.deepNight,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.summitGold,
        onPrimary: AppColors.deepNight,
        secondary: AppColors.haze,
        surface: AppColors.midnight,
        onSurface: AppColors.textOnDark,
        error: AppColors.danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.textOnDark,
        displayColor: AppColors.textOnDark,
      ),
      splashFactory: InkRipple.splashFactory,
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.midnight,
        contentTextStyle: TextStyle(color: AppColors.textOnDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    );
  }

  // Shared text styles so every screen reads the same.
  static const TextStyle display = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.6,
    color: AppColors.textOnDark,
  );

  static const TextStyle title = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: AppColors.textOnDark,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14.5,
    height: 1.45,
    color: AppColors.textMuted,
  );

  static const TextStyle label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.1,
    color: AppColors.textFaint,
  );
}

class SmoothPageRoute<T> extends PageRouteBuilder<T> {
  SmoothPageRoute({required WidgetBuilder builder})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return AnimatedBuilder(
              animation: Listenable.merge([animation, secondaryAnimation]),
              child: child,
              builder: (context, child) {
                final incomingProgress = Curves.easeInOutCubic.transform(
                  animation.value,
                );
                final outgoingProgress = Curves.easeInOutCubic.transform(
                  secondaryAnimation.value,
                );
                final blurSigma = ((1 - incomingProgress) > outgoingProgress
                        ? 1 - incomingProgress
                        : outgoingProgress) *
                    5;

                return Opacity(
                  opacity:
                      0.9 + incomingProgress * 0.1 - outgoingProgress * 0.06,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: blurSigma,
                      sigmaY: blurSigma,
                    ),
                    child: child,
                  ),
                );
              },
            );
          },
        );
}
