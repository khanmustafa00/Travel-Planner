import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// Just the blurred photo + scrim, no Scaffold wrapper.
///
/// Use this inside a `Stack` within an existing `Scaffold.body` when you need
/// the mountain backdrop but already have a NavigationBar or other chrome.
class BackdropLayer extends StatelessWidget {
  const BackdropLayer({super.key, this.blurSigma = 3, this.scrimStrength = 0.68});

  final double blurSigma;
  final double scrimStrength;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _BackdropImage(blurSigma: blurSigma),
        _Scrim(strength: scrimStrength),
      ],
    );
  }
}

/// Full-screen Baltistan backdrop used by every auth screen.
///
/// Uses a high-contrast, navy-tinted treatment of `assets/images/baltistan.jpg`
/// for an engraved illustration effect. If the asset is missing, it falls back
/// to a hand-painted mountain range.
class MountainBackdrop extends StatelessWidget {
  const MountainBackdrop({
    super.key,
    required this.child,
    this.blurSigma = 3,
    this.scrimStrength = 0.68,
  });

  final Widget child;

  /// How much haze sits over the photo. Higher = softer / hazier.
  final double blurSigma;

  /// Multiplier on the darkening gradient. Raise it if your photo is bright.
  final double scrimStrength;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.deepNight,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.deepNight,
        // Let the backdrop stay full-bleed instead of being squashed by the
        // keyboard; the screens themselves scroll.
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: _BackdropImage(blurSigma: blurSigma)),
            Positioned.fill(child: _Scrim(strength: scrimStrength)),
            SafeArea(child: child),
          ],
        ),
      ),
    );
  }
}

class _BackdropImage extends StatelessWidget {
  const _BackdropImage({required this.blurSigma});

  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ui.ImageFilter.blur(
        sigmaX: blurSigma,
        sigmaY: blurSigma,
        tileMode: TileMode.clamp,
      ),
      child: Transform.scale(
        scale: 1.08,
        child: Image.asset(
          'assets/images/baltistan.jpg',
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              const PaintedMountains(),
        ),
      ),
    );
  }
}

/// Darkening gradient. This is what guarantees white text stays legible no
/// matter which photo you drop in.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.strength});

  final double strength;

  @override
  Widget build(BuildContext context) {
    int alpha(double fraction) =>
        (255 * (fraction * strength).clamp(0.0, 1.0)).round();

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.deepNight.withAlpha(alpha(0.72)),
            AppColors.midnight.withAlpha(alpha(0.52)),
            AppColors.deepNight.withAlpha(alpha(0.82)),
            AppColors.deepNight.withAlpha(alpha(0.96)),
          ],
          stops: const [0.0, 0.34, 0.72, 1.0],
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Hand-painted fallback: gradient sky, low sun glow, four hazy ridge lines.
class PaintedMountains extends StatelessWidget {
  const PaintedMountains({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MountainPainter(),
      size: Size.infinite,
      isComplex: true,
      willChange: false,
    );
  }
}

class _MountainPainter extends CustomPainter {
  /// Ridge silhouettes, far to near. Coordinates are fractions of the canvas.
  static const List<List<Offset>> _ridges = <List<Offset>>[
    <Offset>[
      Offset(0.00, 0.57),
      Offset(0.11, 0.44),
      Offset(0.21, 0.51),
      Offset(0.33, 0.38),
      Offset(0.45, 0.49),
      Offset(0.57, 0.41),
      Offset(0.70, 0.50),
      Offset(0.84, 0.43),
      Offset(1.00, 0.54),
    ],
    <Offset>[
      Offset(0.00, 0.66),
      Offset(0.10, 0.56),
      Offset(0.20, 0.63),
      Offset(0.31, 0.51),
      Offset(0.43, 0.61),
      Offset(0.53, 0.54),
      Offset(0.67, 0.64),
      Offset(0.81, 0.55),
      Offset(1.00, 0.66),
    ],
    <Offset>[
      Offset(0.00, 0.77),
      Offset(0.14, 0.66),
      Offset(0.27, 0.74),
      Offset(0.41, 0.63),
      Offset(0.55, 0.73),
      Offset(0.69, 0.66),
      Offset(0.83, 0.75),
      Offset(1.00, 0.70),
    ],
    <Offset>[
      Offset(0.00, 0.89),
      Offset(0.18, 0.80),
      Offset(0.37, 0.87),
      Offset(0.53, 0.79),
      Offset(0.71, 0.88),
      Offset(0.89, 0.81),
      Offset(1.00, 0.86),
    ],
  ];

  static const List<Color> _ridgeColors = <Color>[
    Color(0xFF526C80),
    Color(0xFF354D62),
    Color(0xFF20384D),
    Color(0xFF0D2234),
  ];

  static const LinearGradient _hazeBand = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0x00C7D3DE),
      Color(0x2EC7D3DE),
      Color(0x00C7D3DE),
    ],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Rect full = Rect.fromLTWH(0, 0, w, h);

    // Sky
    canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFF071827),
            Color(0xFF1B3A54),
            Color(0xFF60798C),
            Color(0xFF9AA7B1),
          ],
          stops: <double>[0.0, 0.33, 0.58, 0.82],
        ).createShader(full),
    );

    // Low sun glow behind the range
    final Offset sunCentre = Offset(w * 0.70, h * 0.50);
    final double sunRadius = h * 0.26;
    canvas.drawCircle(
      sunCentre,
      sunRadius,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[Color(0x668DA6BA), Color(0x008DA6BA)],
        ).createShader(Rect.fromCircle(center: sunCentre, radius: sunRadius)),
    );

    // Ridges, each with a haze band tucked in front of it
    for (int i = 0; i < _ridges.length; i++) {
      _drawRidge(canvas, size, _ridges[i], _ridgeColors[i]);

      final Rect band = Rect.fromLTWH(0, h * (0.50 + i * 0.105), w, h * 0.085);
      canvas.drawRect(band, Paint()..shader = _hazeBand.createShader(band));
    }
  }

  void _drawRidge(Canvas canvas, Size size, List<Offset> pts, Color color) {
    final Path path = Path()..moveTo(0, size.height);
    for (final Offset p in pts) {
      path.lineTo(p.dx * size.width, p.dy * size.height);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MountainPainter oldDelegate) => false;
}
