import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';

/// Full-screen page showing complete trip details.
class ParentTripDetailsScreen extends StatelessWidget {
  final StudentBusTransit transit;

  const ParentTripDetailsScreen({super.key, required this.transit});

  String _fmtNum(double? v, {int decimals = 0}) {
    if (v == null) return '--';
    if (decimals == 0) return v.round().toString();
    return v.toStringAsFixed(decimals);
  }

  String _fmtTime(double? sec) {
    if (sec == null) return '--';
    final s = sec.round();
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '${r}s';
    return '${m}m ${r}s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final distKm = derivedDistanceKm(transit);
    final elapsedSec = derivedElapsedSec(transit);
    final avgKph = transit.avgSpeedKph ??
        ((distKm != null && elapsedSec != null && elapsedSec > 0)
            ? distKm / (elapsedSec / 3600)
            : null);
    final stopsLabel = transit.stopsCount?.toString() ??
        (transit.stops.isNotEmpty ? transit.stops.length.toString() : '--');

    final metrics = <_DetailMetric>[
      _DetailMetric('Trip Time', _fmtTime(transit.tripTimeSec), const Color(0xFFFBBF24)),
      _DetailMetric('Elapsed Time', _fmtTime(elapsedSec), const Color(0xFFFBBF24)),
      _DetailMetric('Distance', '${_fmtNum(distKm, decimals: 1)} KM', const Color(0xFF3B82F6)),
      _DetailMetric('Current Speed', '${_fmtNum(transit.currentSpeed)} km/h', const Color(0xFF3B82F6)),
      _DetailMetric('Avg Speed', '${_fmtNum(avgKph, decimals: 1)} km/h', const Color(0xFF8B5CF6)),
      _DetailMetric('Max Speed', '${_fmtNum(transit.maxSpeedKph, decimals: 1)} km/h', const Color(0xFF8B5CF6)),
      _DetailMetric('Stops', stopsLabel, const Color(0xFF10B981)),
      _DetailMetric('Remaining', '${_fmtNum(transit.remainingKm, decimals: 1)} km', const Color(0xFF10B981)),
      _DetailMetric('ETA', transit.estimatedMinutes > 0 ? '${transit.estimatedMinutes} min' : '--', const Color(0xFF10B981)),
      _DetailMetric('Bus', transit.busNumber, const Color(0xFF6366F1)),
    ];

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      appBar: AppBar(
        title: const Text('Trip Details'),
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.6,
        ),
        itemCount: metrics.length,
        itemBuilder: (context, index) {
          final m = metrics[index];
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.08),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  m.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  m.value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: m.color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DetailMetric {
  final String label;
  final String value;
  final Color color;
  _DetailMetric(this.label, this.value, this.color);
}
