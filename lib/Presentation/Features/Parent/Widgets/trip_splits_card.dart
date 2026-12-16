import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Screens/parent_trip_splits_screen.dart';
import 'google_bus_map_markers.dart';

class TripSplitsCard extends StatefulWidget {
  final StudentBusTransit transit;

  const TripSplitsCard({super.key, required this.transit});

  @override
  State<TripSplitsCard> createState() => _TripSplitsCardState();
}

class _TripSplitsCardState extends State<TripSplitsCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final transit = widget.transit;
    // Follows the app theme; translucent fill, no blur.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMuted = isDark ? Colors.white54 : const Color(0xFF64748B);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final splits = derivedTripSplits(transit);
    // Collapsed: latest 3 splits only. Expanded: all rows.
    final visibleSplits = (_expanded || splits.length <= 3)
        ? splits
        : splits.sublist(splits.length - 3);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.10)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Splits',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary)),
          const SizedBox(height: 8),
          if (splits.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No splits yet.',
                  style: TextStyle(fontSize: 12, color: textMuted)),
            )
          else ...[
            // header
            Row(
              children: [
                Expanded(child: Text('km', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textMuted))),
                Expanded(child: Text('time', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textMuted))),
                Expanded(child: Text('avg speed', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textMuted))),
              ],
            ),
            const Divider(height: 12),
            ...visibleSplits.map((s) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('${s.km}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary))),
                      Expanded(child: Text(_fmt(s.timeSec), style: TextStyle(fontSize: 13, color: textPrimary))),
                      Expanded(child: Text('${s.avgSpeedKph.toStringAsFixed(1)} km/h',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF22D3EE)))),
                    ],
                  ),
                )),
            if (splits.length > 3)
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ParentTripSplitsScreen(transit: transit),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.chevron_right_rounded, size: 28),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _fmt(double sec) {
    final s = sec.round();
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '${r}s';
    return '${m}m ${r}s';
  }
}