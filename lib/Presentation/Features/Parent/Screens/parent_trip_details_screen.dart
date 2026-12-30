import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';
import '../Widgets/google_bus_map_widget.dart';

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
    if (m < 60) return '${m}m ${r}s';
    final h = m ~/ 60;
    final rm = m % 60;
    return '${h}h ${rm}m';
  }

  String _fmtClock(DateTime? dt) {
    if (dt == null) return '--';
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${h.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $ampm';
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
    final progressPct = (transit.progressFraction * 100).clamp(0, 100).toStringAsFixed(0);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF050505) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Trip Details'),
        backgroundColor: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Status header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardDeco(isDark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.directions_bus_rounded, color: Color(0xFF2DD4BF)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            transit.busNumber,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                          ),
                          Text(
                            transit.routeName,
                            style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    _statusChip(transit),
                  ],
                ),
                const SizedBox(height: 12),
                _infoRow(isDark, Icons.place_rounded, 'Destination', transit.destinationTitle),
                const SizedBox(height: 6),
                _infoRow(isDark, Icons.location_on_rounded, 'Pickup', cleanPickupName(transit.pickupLocation).isEmpty ? '--' : cleanPickupName(transit.pickupLocation)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Map preview
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 180,
              child: GoogleBusMapWidget(
                transit: transit,
                isInteractive: false,
                showControls: false,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Timing
          _sectionTitle(isDark, 'Timing'),
          const SizedBox(height: 8),
          _metricGrid(isDark, [
            _M('Boarded At', _fmtClock(transit.boardedAt), const Color(0xFFFBBF24)),
            _M('Arrived At', _fmtClock(transit.reachedAt), const Color(0xFF10B981)),
            _M('Trip Time', _fmtTime(transit.tripTimeSec), const Color(0xFFFBBF24)),
            _M('Elapsed', _fmtTime(elapsedSec), const Color(0xFFFBBF24)),
            _M('ETA', transit.estimatedMinutes > 0 ? '${transit.estimatedMinutes} min' : '--', const Color(0xFF10B981)),
            _M('Progress', '$progressPct%', const Color(0xFF2DD4BF)),
          ]),
          const SizedBox(height: 12),

          // Distance & Speed
          _sectionTitle(isDark, 'Distance & Speed'),
          const SizedBox(height: 8),
          _metricGrid(isDark, [
            _M('Distance', '${_fmtNum(distKm, decimals: 1)} km', const Color(0xFF3B82F6)),
            _M('Remaining', '${_fmtNum(transit.remainingKm, decimals: 1)} km', const Color(0xFF3B82F6)),
            _M('Current Speed', '${_fmtNum(transit.currentSpeed)} km/h', const Color(0xFF8B5CF6)),
            _M('Avg Speed', '${_fmtNum(avgKph, decimals: 1)} km/h', const Color(0xFF8B5CF6)),
            _M('Max Speed', '${_fmtNum(transit.maxSpeedKph, decimals: 1)} km/h', const Color(0xFF8B5CF6)),
            _M('Stops', stopsLabel, const Color(0xFF10B981)),
          ]),
          const SizedBox(height: 12),

          // Driver
          _sectionTitle(isDark, 'Driver'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _cardDeco(isDark),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                  child: const Icon(Icons.person_rounded, color: Color(0xFF2DD4BF)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(transit.driverName.isNotEmpty ? transit.driverName : 'Driver', style: TextStyle(fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                      const SizedBox(height: 2),
                      Text(
                        [if (transit.driverRating.isNotEmpty) '★ ${transit.driverRating}', if (transit.driverExperience.isNotEmpty) transit.driverExperience].join('  ·  '),
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                      ),
                      if (transit.driverPhone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(transit.driverPhone, style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569))),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Stops
          if (transit.stops.isNotEmpty) ...[
            _sectionTitle(isDark, 'Stops'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: _cardDeco(isDark),
              child: Column(
                children: [
                  for (int i = 0; i < transit.stops.length; i++) ...[
                    Row(
                      children: [
                        Icon(
                          transit.stops[i].isCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: transit.stops[i].isCompleted ? const Color(0xFF10B981) : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            transit.stops[i].name.isNotEmpty ? transit.stops[i].name : 'Stop ${i + 1}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: transit.stops[i].isCompleted ? FontWeight.w600 : FontWeight.w400,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (transit.stops[i].scheduledTime.isNotEmpty)
                          Text(
                            transit.stops[i].scheduledTime,
                            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                          ),
                      ],
                    ),
                    if (i < transit.stops.length - 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 4, bottom: 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(width: 2, height: 14, color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(StudentBusTransit t) {
    final label = t.stageLabel;
    final color = t.isReached ? const Color(0xFF10B981) : const Color(0xFF2DD4BF);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _sectionTitle(bool isDark, String title) {
    return Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0F172A)));
  }

  Widget _infoRow(bool isDark, IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
        const SizedBox(width: 8),
        Text('$label: ', style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
        Expanded(child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A)), overflow: TextOverflow.ellipsis)),
      ],
    );
  }

  Widget _metricGrid(bool isDark, List<_M> metrics) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.8,
      ),
      itemCount: metrics.length,
      itemBuilder: (context, index) {
        final m = metrics[index];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: _cardDeco(isDark),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(m.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
              const SizedBox(height: 4),
              Text(m.value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: m.color), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        );
      },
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

class _M {
  final String label;
  final String value;
  final Color color;
  _M(this.label, this.value, this.color);
}
