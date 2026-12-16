import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import 'google_bus_map_markers.dart';

/// "Trip Details" card: two-column grid of labeled metrics.
class TripDetailsCard extends StatelessWidget {
  final StudentBusTransit transit;

  const TripDetailsCard({super.key, required this.transit});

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
    // Follows the app theme; translucent fill, no blur.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMuted = isDark ? Colors.white54 : const Color(0xFF64748B);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);

    // Real values derivable from the live GPS track/clock; server fields
    // win when present. Trip Time / Max / Halted need server aggregation.
    final distKm = derivedDistanceKm(transit);
    final elapsedSec = derivedElapsedSec(transit);
    final avgKph = transit.avgSpeedKph ??
        ((distKm != null && elapsedSec != null && elapsedSec > 0)
            ? distKm / (elapsedSec / 3600)
            : null);
    final stopsLabel = transit.stopsCount?.toString() ??
        (transit.stops.isNotEmpty ? transit.stops.length.toString() : '--');

    final metrics = <_Metric>[
      _Metric('Trip Time', _fmtTime(transit.tripTimeSec), const Color(0xFFFBBF24)),
      _Metric('Elapsed Time', _fmtTime(elapsedSec), const Color(0xFFFBBF24)),
      _Metric('Distance', '${_fmtNum(distKm, decimals: 1)} KM', const Color(0xFF3B82F6)),
      _Metric('Current Speed', '${_fmtNum(transit.currentSpeed)} km/h', const Color(0xFF22D3EE)),
      _Metric('Avg Speed', '${_fmtNum(avgKph)} km/h', const Color(0xFF22D3EE)),
      _Metric('Max Speed', '${_fmtNum(transit.maxSpeedKph)} km/h', const Color(0xFF22D3EE)),
      _Metric('Halted Time', _fmtTime(transit.haltedTimeSec), const Color(0xFFEF4444)),
      _Metric('Stops', stopsLabel, textPrimary),
      _Metric('Boarded At',
          transit.boardedAt.toLocal().toString().substring(11, 16), textPrimary),
    ];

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
          Text('Trip Details',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textPrimary)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.2,
            children: metrics
                .map((m) => _MetricTile(metric: m, muted: textMuted))
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _Metric {
  final String label;
  final String value;
  final Color valueColor;
  const _Metric(this.label, this.value, this.valueColor);
}

class _MetricTile extends StatelessWidget {
  final _Metric metric;
  final Color muted;
  const _MetricTile({required this.metric, required this.muted});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(metric.label,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(metric.value,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: metric.valueColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ],
    );
  }
}