import 'package:flutter/material.dart';

import '../Models/parent_models.dart';
import '../Screens/parent_trip_timeline_screen.dart';
import 'google_bus_map_markers.dart';

class TripTimelineCard extends StatefulWidget {
  final StudentBusTransit transit;

  const TripTimelineCard({super.key, required this.transit});

  @override
  State<TripTimelineCard> createState() => _TripTimelineCardState();
}

class _TripTimelineCardState extends State<TripTimelineCard> {
  bool _expanded = false;

  /// Server timeline wins; otherwise derive from real transit fields
  /// (boarded time, pickup, completed stops, arrival).
  List<TripTimelineEvent> _derivedEvents(StudentBusTransit t) {
    if (t.tripTimeline != null && t.tripTimeline!.isNotEmpty) {
      return t.tripTimeline!;
    }
    if (kDemoTripData) {
      // TEMP dummy timeline for UI review (remove with kDemoTripData).
      final base = t.boardedAt;
      final pickup = cleanPickupName(t.pickupLocation);
      TripTimelineEvent at(int minutes, String label) => TripTimelineEvent(
          label: label, at: base.add(Duration(minutes: minutes)));
      return [
        TripTimelineEvent(label: 'Boarded', at: base),
        at(1, pickup.isNotEmpty ? 'Started from $pickup' : 'Started trip'),
        at(6, 'Passed Nandyal'),
        at(11, 'Halted at Market for 3 min'),
        at(14, 'Resumed'),
        at(18, 'Passed School Zone'),
        at(23, 'Stopped at Junction for 2 min'),
        at(28, 'Passed Old Town'),
        at(33, 'Halted at Signal for 1 min'),
        at(34, 'Resumed'),
        at(39, 'Passed Railway Crossing'),
        if (t.isReached && t.reachedAt != null)
          TripTimelineEvent(
              label: 'Arrived at ${t.destinationTitle}', at: t.reachedAt)
        else
          TripTimelineEvent(
              label: t.isVehicleMoving ? 'On route' : 'Halted'),
      ];
    }
    final events = <TripTimelineEvent>[
      TripTimelineEvent(label: 'Boarded', at: t.boardedAt),
    ];
    if (t.pickupLocation.trim().isNotEmpty) {
      events.add(TripTimelineEvent(
          label: 'Started from ${cleanPickupName(t.pickupLocation)}',
          at: t.boardedAt));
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
          label: 'Arrived at ${t.destinationTitle}', at: t.reachedAt));
    } else if (t.isServerStream) {
      events.add(TripTimelineEvent(
          label: t.isVehicleMoving ? 'On route' : 'Halted'));
    }
    return events;
  }

  @override
  Widget build(BuildContext context) {
    final transit = widget.transit;
    // Follows the app theme; translucent fill, no blur.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMuted = isDark ? Colors.white54 : const Color(0xFF64748B);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final events = _derivedEvents(transit);
    // Collapsed: Boarded (first) + latest 2 = 3 rows. Expanded: all.
    final visibleEvents = (_expanded || events.length <= 3)
        ? events
        : [events.first, ...events.sublist(events.length - 2)];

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
          Text('Trip Timeline',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary)),
          const SizedBox(height: 8),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No events yet.',
                  style: TextStyle(fontSize: 12, color: textMuted)),
            )
          else ...[
            ...visibleEvents.map((e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(top: 5, right: 10),
                        decoration: const BoxDecoration(
                          color: Color(0xFF2DD4BF),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.label,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary)),
                            if (e.at != null)
                              Text(
                                e.at!.toLocal().toString().substring(11, 16),
                                style: TextStyle(fontSize: 11, color: textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
            if (events.length > 3)
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ParentTripTimelineScreen(transit: transit),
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
}