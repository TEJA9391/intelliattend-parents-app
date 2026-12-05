import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intelli_attend_faculty/Theme/app_theme.dart';

/// Circular avatar showing the peer's profile image (when available) or a clean
/// person avatar icon, with an optional online ring and presence dot.
class PeerAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final Color? backgroundColor;
  final double radius;
  final bool isOnline;
  final bool showOnlineDot;

  const PeerAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.backgroundColor,
    this.radius = 24,
    this.isOnline = false,
    this.showOnlineDot = false,
  });

  /// Neutral gray backdrop for default peer avatars across light and dark themes.
  static Color colorFor(String name, BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF3F4650) : const Color(0xFFC5CCD4);
  }

  @override
  Widget build(BuildContext context) {
    final bool hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final onlineRing = isOnline && showOnlineDot;
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hasImage ? Colors.transparent : colorFor(name, context),
        border: onlineRing
            ? Border.all(color: AppTheme.greenOnline, width: 2.5)
            : null,
      ),
      child: ClipOval(
        child: hasImage
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                width: radius * 2,
                height: radius * 2,
                errorWidget: (_, __, ___) => _defaultIcon(context),
                placeholder: (_, __) => _defaultIcon(context),
              )
            : _defaultIcon(context),
      ),
    );
  }

  Widget _defaultIcon(BuildContext context) {
    final bg = backgroundColor ?? colorFor(name, context);
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
      ),
      child: Center(
        child: Icon(
          Icons.person_rounded,
          color: Colors.white,
          size: radius * 1.18,
        ),
      ),
    );
  }
}

/// Small green dot indicating the peer is online, overlaid on an avatar.
class OnlineDot extends StatelessWidget {
  final double size;

  const OnlineDot({super.key, this.size = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.greenOnline,
        border: Border.all(color: AppTheme.bg(context), width: 2),
      ),
    );
  }
}
