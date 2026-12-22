import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';

/// Full-screen page showing all trip split details.
class ParentTripSplitsScreen extends StatelessWidget {
  final StudentBusTransit transit;

  const ParentTripSplitsScreen({super.key, required this.transit});

  String _fmtTime(double sec) {
    final s = sec.round();
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '${r}s';
    return '${m}m ${r}s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final splits = derivedTripSplits(transit);

    final totalDist = splits.isNotEmpty ? splits.last.km.toDouble() : (derivedDistanceKm(transit) ?? 0);
    final totalTimeSec = splits.fold<double>(0, (p, s) => p + s.timeSec);
    final avgSpeed = splits.isNotEmpty
        ? splits.map((s) => s.avgSpeedKph).reduce((a, b) => a + b) / splits.length
        : (transit.avgSpeedKph ?? 0);
    final fastest = splits.isEmpty ? null : splits.reduce((a, b) => a.timeSec <= b.timeSec ? a : b);
    final slowest = splits.isEmpty ? null : splits.reduce((a, b) => a.timeSec >= b.timeSec ? a : b);
    final maxTime = splits.isEmpty ? 1.0 : splits.map((s) => s.timeSec).reduce((a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF050505) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Trip Splits'),
        backgroundColor: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: splits.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.speed_rounded, size: 40, color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                    const SizedBox(height: 8),
                    Text('No split data available', style: TextStyle(fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                    const SizedBox(height: 4),
                    Text('Splits appear when the trip has real distance/time data.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Summary
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: _cardDeco(isDark),
                  child: Row(
                    children: [
                      _summaryItem(isDark, 'Distance', '${totalDist.toStringAsFixed(1)} km', const Color(0xFF3B82F6)),
                      _summaryItem(isDark, 'Time', _fmtTime(totalTimeSec), const Color(0xFFFBBF24)),
                      _summaryItem(isDark, 'Avg Speed', '${avgSpeed.toStringAsFixed(1)} km/h', const Color(0xFF8B5CF6)),
                      _summaryItem(isDark, 'Splits', '${splits.length}', const Color(0xFF2DD4BF)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Header row
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      SizedBox(width: 44, child: Text('KM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? Colors.white54 : const Color(0xFF64748B)))),
                      Expanded(child: Text('TIME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? Colors.white54 : const Color(0xFF64748B)))),
                      SizedBox(width: 70, child: Text('AVG', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isDark ? Colors.white54 : const Color(0xFF64748B)))),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Split rows
                ...splits.map((split) {
                  final barWidth = maxTime > 0 ? (split.timeSec / maxTime).clamp(0.05, 1.0) : 0.05;
                  final isFast = fastest != null && split.km == fastest.km;
                  final isSlow = slowest != null && split.km == slowest.km && splits.length > 1;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: _cardDeco(isDark),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2DD4BF).withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text('${split.km}', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF2DD4BF))),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(_fmtTime(split.timeSec), style: TextStyle(fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                                  if (isFast) ...[
                                    const SizedBox(width: 6),
                                    _tag('Fastest', const Color(0xFF10B981)),
                                  ],
                                  if (isSlow) ...[
                                    const SizedBox(width: 6),
                                    _tag('Slowest', const Color(0xFFF59E0B)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: barWidth,
                                  minHeight: 6,
                                  backgroundColor: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                                  valueColor: AlwaysStoppedAnimation<Color>(isSlow ? const Color(0xFFF59E0B) : const Color(0xFF2DD4BF)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 70,
                          child: Text(
                            '${split.avgSpeedKph.toStringAsFixed(1)} km/h',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                if (fastest != null && slowest != null && splits.length > 1) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: _cardDeco(isDark),
                    child: Text(
                      'Fastest: Km ${fastest.km} (${_fmtTime(fastest.timeSec)})  ·  Slowest: Km ${slowest.km} (${_fmtTime(slowest.timeSec)})',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _summaryItem(bool isDark, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color)),
    );
  }

  BoxDecoration _cardDeco(bool isDark) {
    return BoxDecoration(
      color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.black.withValues(alpha: 0.08)),
    );
  }
}
