import 'dart:ui';

import 'package:flutter/material.dart';

/// Liquid-glass container. Blur is OFF by default for cards (translucent fill
/// only) and ON for the two top buttons + freshness chip. `GLASS_BLUR`
/// dart-define can disable blur globally for perf testing.
class GlassCard extends StatelessWidget {
  final Widget child;
  final double radius;
  final bool blur;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final Color? borderColor;

  const GlassCard({
    super.key,
    required this.child,
    this.radius = 28,
    this.blur = false,
    this.padding = const EdgeInsets.all(16),
    this.fill,
    this.borderColor,
  });

  static bool get blurEnabled {
    if (!const bool.fromEnvironment('GLASS_BLUR', defaultValue: true)) {
      return false;
    }
    final binding = WidgetsFlutterBinding.ensureInitialized();
    return !binding.platformDispatcher.accessibilityFeatures.reduceMotion;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBlur = blur && blurEnabled;
    final baseFill = fill ??
        (isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.04));
    final border = borderColor ??
        Colors.white.withValues(alpha: isDark ? 0.12 : 0.18);

    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: baseFill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 1),
      ),
      child: child,
    );

    if (effectiveBlur) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: content,
        ),
      );
    }
    return content;
  }
}