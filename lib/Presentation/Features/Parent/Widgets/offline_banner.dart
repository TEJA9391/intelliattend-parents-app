import 'package:flutter/material.dart';

/// Reusable offline indicator shown at the top of scrollable content.
/// Uses only semantic colors; no blue. Hidden when online.
class OfflineBanner extends StatelessWidget {
  final bool isOffline;
  final String message;

  const OfflineBanner({
    super.key,
    required this.isOffline,
    this.message =
        'You are offline. Showing last known data; actions may be delayed.',
  });

  @override
  Widget build(BuildContext context) {
    if (!isOffline) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Offline. $message',
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFB45309).withValues(alpha: isDark ? 0.25 : 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color(0xFFB45309).withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.wifi_off_rounded, size: 16, color: Color(0xFFB45309)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF7C2D12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}