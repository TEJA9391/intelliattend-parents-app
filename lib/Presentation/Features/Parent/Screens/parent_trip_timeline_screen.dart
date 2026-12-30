import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';
import '../Widgets/google_bus_map_widget.dart';

/// Full-screen page showing the complete trip timeline.
class ParentTripTimelineScreen extends StatelessWidget {
  final StudentBusTransit transit;

  const ParentTripTimelineScreen({super.key, required this.transit});

  String _fmtClock(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${h.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $ampm';
  }

  String _fmtDur(double? sec) {
    if (sec == null) return '--';
    final s = sec.round();
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '${r}s';
    if (m < 60) return '${m}m ${r}s';
    final h = m ~/ 60;
    return '${h}h ${m % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final events = (transit.tripTimeline != null && transit.tripTimeline!.isNotEmpty)
        ? transit.tripTimeline!
        : _derivedEvents(transit);
    final distKm = derivedDistanceKm(transit);
    final elapsedSec = derivedElapsedSec(transit);
    final start = transit.boardedAt;
    final end = transit.reachedAt ?? transit.deboardedAt;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF050505) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Trip Timeline'),
        backgroundColor: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Map
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 180,
              child: GoogleBusMapWidget(
                transit: transit,
                isInteractive: true,
                showControls: true,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Summary
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _cardDeco(isDark),
            child: Row(
              children: [
                _summary(isDark, 'Start', _fmtClock(start), const Color(0xFF2DD4BF)),
                _summary(isDark, 'End', _fmtClock(end), const Color(0xFF10B981)),
                _summary(isDark, 'Duration', _fmtDur(elapsedSec), const Color(0xFFFBBF24)),
                _summary(isDark, 'Distance', distKm != null ? '${distKm.toStringAsFixed(1)} km' : '--', const Color(0xFF3B82F6)),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Text('Events', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0F172A))),
          const SizedBox(height: 10),

          if (events.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _cardDeco(isDark),
              child: Column(
                children: [
                  Icon(Icons.timeline_rounded, size: 36, color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                  const SizedBox(height: 8),
                  Text('No timeline events available', style: TextStyle(fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                  const SizedBox(height: 4),
                  Text('Events will appear as the trip progresses.', style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
                ],
              ),
            )
          else
            ...events.asMap().entries.map((e) {
              final idx = e.key;
              final event = e.value;
              final isLast = idx == events.length - 1;
              final icon = _iconForLabel(event.label);
              final color = _colorForLabel(event.label);
              final timeStr = _fmtClock(event.at);

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 32,
                    child: Column(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 14, color: color),
                        ),
                        if (!isLast)
                          Container(width: 2, height: 44, color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: _cardDeco(isDark),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(event.label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: isDark ? Colors.white : const Color(0xFF0F172A))),
                                const SizedBox(height: 2),
                                Text(
                                  _subtitleFor(event, transit),
                                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(timeStr, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : const Color(0xFF475569))),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }

  String _subtitleFor(TripTimelineEvent event, StudentBusTransit t) {
    final l = event.label.toLowerCase();
    if (l.contains('board')) return 'Bus ${t.busNumber} · ${cleanPickupName(t.pickupLocation).isEmpty ? t.pickupLocation : cleanPickupName(t.pickupLocation)}';
    if (l.contains('arrived') || l.contains('reached')) return t.destinationTitle;
    if (l.contains('halted')) return 'Bus is currently stopped';
    if (l.contains('on route') || l.contains('moving')) return t.isVehicleMoving ? 'Moving now' : 'In transit';
    if (l.contains('deboard')) return 'Trip ended';
    return 'Trip event';
  }

  IconData _iconForLabel(String label) {
    final l = label.toLowerCase();
    if (l.contains('board')) return Icons.login_rounded;
    if (l.contains('arrived') || l.contains('reached')) return Icons.flag_rounded;
    if (l.contains('deboard') || l.contains('exit')) return Icons.logout_rounded;
    if (l.contains('halted') || l.contains('stop')) return Icons.pause_circle_filled_rounded;
    if (l.contains('moving') || l.contains('route')) return Icons.directions_bus_rounded;
    if (l.contains('start')) return Icons.play_circle_fill_rounded;
    return Icons.circle;
  }

  Color _colorForLabel(String label) {
    final l = label.toLowerCase();
    if (l.contains('board')) return const Color(0xFF2DD4BF);
    if (l.contains('arrived') || l.contains('reached')) return const Color(0xFF10B981);
    if (l.contains('deboard') || l.contains('exit')) return const Color(0xFF6366F1);
    if (l.contains('halted')) return const Color(0xFFF59E0B);
    if (l.contains('moving') || l.contains('route')) return const Color(0xFF3B82F6);
    return const Color(0xFF2DD4BF);
  }

  Widget _summary(bool isDark, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color), textAlign: TextAlign.center),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
        ],
      ),
    );
  }

  BoxDecoration _cardDeco(bool isDark) {
    return BoxDecoration(
      color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.black.withValues(alpha: 0.08)),
    );
  }

  List<TripTimelineEvent> _derivedEvents(StudentBusTransit t) {
    final events = <TripTimelineEvent>[];
    events.add(TripTimelineEvent(label: 'Boarded', at: t.boardedAt));
    if (t.pickupLocation.trim().isNotEmpty) {
      events.add(TripTimelineEvent(
        label: 'Started from ${cleanPickupName(t.pickupLocation)}',
        at: t.boardedAt,
      ));
    }
    for (final s in t.stops) {
      if (!s.isCompleted) continue;
      events.add(TripTimelineEvent(
        label: s.name.trim().isNotEmpty ? s.name.trim() : 'Stop',
        at: StudentBusTransit.parseServerDateTime(s.scheduledTime),
      ));
    }
    if (t.isReached && t.reachedAt != null) {
      events.add(TripTimelineEvent(label: 'Arrived at ${t.destinationTitle}', at: t.reachedAt));
    } else if (t.isServerStream) {
      events.add(TripTimelineEvent(label: t.isVehicleMoving ? 'On route' : 'Halted'));
    }
    if (t.deboardedAt != null) {
      events.add(TripTimelineEvent(label: 'Deboarded', at: t.deboardedAt));
    }
    return events;
  }
}
