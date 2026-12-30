import 'package:flutter/material.dart';

import '../../../../Theme/app_theme.dart';

/// Reusable loading / empty / error state view with optional retry.
/// Use to wrap async content so screens show honest states instead of blanks.
class AsyncStateView extends StatelessWidget {
  final bool isLoading;
  final bool isEmpty;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final Widget child;
  final String emptyMessage;
  final String loadingMessage;

  const AsyncStateView({
    super.key,
    required this.isLoading,
    required this.isEmpty,
    this.errorMessage,
    this.onRetry,
    required this.child,
    this.emptyMessage = 'No data available.',
    this.loadingMessage = 'Loading…',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppTheme.accentTeal),
            const SizedBox(height: 12),
            Text(loadingMessage,
                style: TextStyle(
                    fontSize: 12, color: AppTheme.textSecondary(context))),
          ],
        ),
      );
    }
    if (errorMessage != null && errorMessage!.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  size: 40, color: Color(0xFFEF4444)),
              const SizedBox(height: 12),
              Text(errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, color: AppTheme.textSecondary(context))),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.accentTeal,
                    side: BorderSide(
                        color: AppTheme.accentTeal.withValues(alpha: 0.4)),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inbox_outlined,
                  size: 40, color: AppTheme.textSecondary(context)),
              const SizedBox(height: 12),
              Text(emptyMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, color: AppTheme.textSecondary(context))),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Refresh'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.accentTeal,
                    side: BorderSide(
                        color: AppTheme.accentTeal.withValues(alpha: 0.4)),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return child;
  }
}