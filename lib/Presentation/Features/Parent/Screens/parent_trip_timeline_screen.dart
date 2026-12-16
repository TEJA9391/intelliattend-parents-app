import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../Theme/app_theme.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';

/// Full-screen page showing the complete trip timeline.
class ParentTripTimelineScreen extends StatelessWidget {
  final StudentBusTransit transit;

  const ParentTripTimelineScreen({super.key, required this.transit});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final events = (transit.tripTimeline != null && transit.tripTimeline!.isNotEmpty)
        ? transit.tripTimeline!
        : _derivedEvents(transit);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      appBar: AppBar(
        title: const Text('Trip Timeline'),
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: events.isEmpty
          ? Center(
              child: Text(
                'No timeline events available',
                style: TextStyle(
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: events.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final event = events[index];
                final timeStr = event.at != null
                    ? '${event.at!.hour.toString().padLeft(2, '0')}:${event.at!.minute.toString().padLeft(2, '0')}'
                    : '--:--';
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2DD4BF).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Icon(Icons.circle, size: 10, color: Color(0xFF2DD4BF)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              event.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              timeStr,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  List<TripTimelineEvent> _derivedEvents(StudentBusTransit t) {
    if (t.tripTimeline != null && t.tripTimeline!.isNotEmpty) {
      return t.tripTimeline!;
    }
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
      events.add(TripTimelineEvent(
        label: 'Arrived at ${t.destinationTitle}',
        at: t.reachedAt,
      ));
    } else if (t.isServerStream) {
      events.add(TripTimelineEvent(
        label: t.isVehicleMoving ? 'On route' : 'Halted',
      ));
    }
    return events;
  }
}
