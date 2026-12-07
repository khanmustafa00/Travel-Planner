import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Shows a provider-uploaded photo. When [url] is null or empty (nothing was
/// uploaded) or the image fails to load, a plain block with [icon] is shown
/// instead — never a stock or random picture.
class ListingPhoto extends StatelessWidget {
  const ListingPhoto({
    super.key,
    required this.url,
    required this.icon,
    this.color,
    this.iconSize = 48,
  });

  final String? url;
  final IconData icon;
  final Color? color;
  final double iconSize;

  bool get hasPhoto => url != null && url!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (!hasPhoto) return _placeholder();
    return Image.network(
      url!,
      fit: BoxFit.cover,
      width: double.infinity,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : Container(
              color: (color ?? AppColors.glassFillStrong).withAlpha(90),
              child: const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: AppColors.summitGold),
                ),
              ),
            ),
      errorBuilder: (_, __, ___) => _placeholder(),
    );
  }

  Widget _placeholder() => Container(
        key: const ValueKey('listing_photo_placeholder'),
        color: color ?? AppColors.glassFillStrong,
        alignment: Alignment.center,
        child: Icon(icon, size: iconSize, color: Colors.white38),
      );
}
